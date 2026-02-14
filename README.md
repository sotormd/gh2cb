# gh2cb

mirror public github repositories to codeberg

# requirements

[nix](https://nixos.org)

# usage

```bash
nix run github:sotormd/gh2cb -- /path/to/env/file
```

# environment

gh2cb requires a env file with following environment variables:

| variable           | description                           |
| ------------------ | ------------------------------------- |
| `GITHUB_USER`      | your github username                  |
| `CODEBERG_USER`    | your codeberg username                |
| `CODEBERG_TOKEN`   | your codeberg API token               |
| `GITHUB_SSH_KEY`   | path to ssh identity key for github   |
| `CODEBERG_SSH_KEY` | path to ssh identity key for codeberg |

> the codeberg token should be able to read and write to `user` and `repository`
