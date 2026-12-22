# Third-party sources

The app does not build anything from here. The DarkFi code it links comes from Blackhawk's own submodule, at the commit that `BLACKHAWK_PIN` in `.github/workflows/ci.yml` selects.

`./scripts/vendor-darkfi.sh` can download DarkFi at the commit in `docs/upstream/darkfi-revision.txt` into `third_party/darkfi/`, to read the source. That folder is not in Git.
