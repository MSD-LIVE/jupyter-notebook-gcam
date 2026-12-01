# gcam notebook on the JupyterHub 6.1.1 base image

Date: 2026-12-01. Branch `emudhra-ca-update-v2`. Base: `msdlive-platform` `jupyter/base-jupyter-notebook`
(see `NOTES-6.1.1-upgrade.md` there and in `jupyter-notebook-rgcam`). Changed: `Dockerfile` and one line in `notebooks/gcam-scenarios.ipynb`.

Base image (new): Python 3.13.18, R 4.5.3, numpy 2.5.4, pandas 3.1, setuptools 84.2.1, Ubuntu 26.04. Build target `gcam_deploy` (what `docker-compose.yml` uses).

## What changed in `Dockerfile`

- `ARG BASE_TAG=latest` before `FROM`, used by the `gcam_dev` and `gcam_deploy` stages (same pattern as rgcam; the shared build workflow passes `dev` for dev builds).
- **Boost 1.85.0 to 1.84.0** (`libboost-python`, and `libboost-headers` pinned to match). conda-forge has no `libboost-python` 1.85.0 for Python 3.13, so `conda install` failed
  with "Could not solve for environment specs". 1.84.0 is the nearest older version; 1.86+ also exist for py313 and were not tried.
- **`python3.11` to `python3.13`** in the three `COPY --from=gcam_py_dev` lines that copy the compiled Python wrapper. Left as is, Docker would have copied from a path that no longer exists.
- **`remotes` R package installed first**: `devtools::install_deps()` needs it and the new base (R 4.5) no longer ships it. Fails the build if it is not installed.
- **`pip install "setuptools<82"`** in `gcam_deploy`: the Python `gcamwrapper` (`query_library.py`) does `import pkg_resources`, which setuptools removed in version 82 (base has 84).

Unchanged and still working on the new base: building GCAM v7.1 from source (the `tbb` header patch, the Eigen download, the boost include and `libgcc_s` workarounds, `make -j 4 gcam`).

## Notebook / data path

`gcam-scenarios.ipynb`: `GCAMDATA_HOME` was `$HOME/data/gcamdata/`; it is now `<DATA_DIR>/gcamdata/` (`Sys.getenv("DATA_DIR", "/data")`).

`docker-compose.yml` is **unchanged** (mounts `./data:/data`) and it should stay that way: `notebooks/exe/config_reduced.xml` has about 70 paths like `../../data/gcamdata/xml/...`,
relative to `~/notebooks/exe`, so they only resolve through the `~/data` symlink that the Dockerfile creates (`ln -s /data $HOME/data`). Mounting the data somewhere else locally
(as the other downstream repos now do) would break those paths. The base image does not create this symlink.

## eMudhra

Nothing gcam-specific beyond the base. The image downloads from the internet at build time only (GitHub, GitLab, CRAN, conda-forge), using the base's trust store.

## Open issues

- [ ] `config_reduced.xml` also references `data/input/magicc/inputs/input_gases.emk` and `data/input/policy/forcing_target_4p5.xml`, which are not in the dev data downloaded from S3
      (only `gcamdata/` and `restart/`). GCAM ran and solved normally without them (the climate model is off), so they appear unused. Not confirmed.
- [ ] Boost 1.84.0 instead of 1.85.0 for the Python wrapper: built and ran, not compared with the old image's results.
- [ ] R packages (`remotes`, `drake`, `ggplot2`, gcamwrapper's dependencies) are installed from CRAN at build time, unpinned. ggplot2 is now 4.x.
- [ ] `gcamwrapper` and `gcam-core` are pinned to the `gcam-v7.1` tag. Both builds are slow (GCAM compile is several minutes).
- [ ] Tell the gcamwrapper authors that `query_library.py` needs `pkg_resources` (setuptools 82+); then the `setuptools<82` pin can go.
- [ ] The notebook was run against a copy of the notebooks folder (it writes XMLs next to itself) with the data mounted read-only at `/data`, as on AWS. Not tested on AWS.
