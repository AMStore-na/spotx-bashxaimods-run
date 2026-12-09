# SpotX-Bash x aimods — launcher

Runs the latest SpotX-Bash x aimods build: [SpotX-Bash](https://github.com/SpotX-Official/SpotX-Bash)
with usability improvements, kept in sync with the original automatically.

```bash
bash <(curl -sSL https://raw.githubusercontent.com/AMStore-na/spotx-bashxaimods-run/main/run.sh) [flags]
```

or, if process substitution is not available:

```bash
curl -sSL https://raw.githubusercontent.com/AMStore-na/spotx-bashxaimods-run/main/run.sh | bash -s -- [flags]
```

It accepts the same flags as SpotX-Bash, plus `--installdeps` (install missing dependencies without asking).
Use `--help` to list them.

## What it does

1. Downloads the latest build from the `dist` branch of this repository.
2. Checks its signature against the public key written in `run.sh`. **If the check fails, nothing is run.**
3. Runs it with your flags.

Everything happens in a temporary folder that is removed afterwards. `run.sh` is short: read it before running it.

## License

MIT (see `LICENSE`). SpotX-Bash is MIT-licensed by its authors.
