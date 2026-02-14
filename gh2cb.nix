{
  pkgs ? import <nixpkgs> { },
}:

pkgs.writeShellScriptBin "gh2cb" ''
  #!/usr/bin/env bash
  set -euo pipefail
  IFS=$'\n\t'

  if [[ -n "''${1-}" && -f "$1" ]]; then
    source "$1"
    shift
  fi

  # Use Nix-provided tools
  git="${pkgs.git}/bin/git"
  curl="${pkgs.curl}/bin/curl"
  jq="${pkgs.jq}/bin/jq"

  if [[ -z "$GITHUB_USER" || -z "$CODEBERG_USER" || -z "$CODEBERG_TOKEN" ]]; then
      echo "ERROR: Missing GitHub or Codeberg credentials" >&2
      exit 1
  fi

  if [[ ! -f "$GITHUB_SSH_KEY" ]]; then
      echo "ERROR: GitHub SSH key not found at $GITHUB_SSH_KEY" >&2
      exit 1
  fi

  if [[ ! -f "$CODEBERG_SSH_KEY" ]]; then
      echo "ERROR: Codeberg SSH key not found at $CODEBERG_SSH_KEY" >&2
      exit 1
  fi

  WORKDIR=$("${pkgs.coreutils}/bin/mktemp" -d)
  trap 'rm -rf "$WORKDIR"' EXIT

  echo "Fetching public GitHub repos for $GITHUB_USER..."
  repos=""
  page=1
  while :; do
      page_repos=$("$curl" -sS "https://api.github.com/users/$GITHUB_USER/repos?per_page=100&page=$page" \
                     | "$jq" -r '.[] | select(.fork==false) | .name')
      [[ -z "$page_repos" ]] && break
      repos+="$page_repos"$'\n'
      ((page++))
  done

  if [[ -z "$repos" ]]; then
      echo "No public repos found for $GITHUB_USER"
      exit 0
  fi

  for repo in $repos; do
      if [[ ! "$repo" =~ ^[a-zA-Z0-9._-]+$ ]]; then
          echo "Skipping invalid repo name: $repo" >&2
          continue
      fi

      echo "[$("${pkgs.coreutils}/bin/date" '+%Y-%m-%d %H:%M:%S')] Processing $repo ..."

      status=$("$curl" -s -o /dev/null -w "%{http_code}" \
          -H "Authorization: token $CODEBERG_TOKEN" \
          "https://codeberg.org/api/v1/repos/$CODEBERG_USER/$repo")

      if [ "$status" -eq 404 ]; then
          echo "Creating repo $repo on Codeberg..."
          "$curl" -sS -X POST -H "Authorization: token $CODEBERG_TOKEN" \
               -H "Content-Type: application/json" \
               -d "{\"name\":\"$repo\",\"private\":false}" \
               "https://codeberg.org/api/v1/user/repos"
      elif [ "$status" -ne 200 ]; then
          echo "Failed to check repo $repo on Codeberg: HTTP $status" >&2
          continue
      fi

      REPO_DIR="$WORKDIR/$repo.git"
      GIT_SSH_COMMAND="ssh -i $GITHUB_SSH_KEY -o IdentitiesOnly=yes" \
          "$git" clone --mirror "git@github.com:$GITHUB_USER/$repo.git" "$REPO_DIR"

      pushd "$REPO_DIR" > /dev/null

      "$git" remote remove codeberg 2>/dev/null || true
      "$git" remote add codeberg "git@codeberg.org:$CODEBERG_USER/$repo.git"

      if ! GIT_SSH_COMMAND="ssh -i $CODEBERG_SSH_KEY -o IdentitiesOnly=yes" \
           "$git" push --mirror codeberg; then
          echo "WARNING: Push failed for $repo" >&2
      else
          echo "Successfully mirrored $repo to Codeberg"
      fi

      popd > /dev/null
  done

  echo "All done!"
''
