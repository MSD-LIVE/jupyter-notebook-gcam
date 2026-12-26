# gcam notebook on the JupyterHub 6.1.1 base image

Changed: `Dockerfile` and one line in `notebooks/gcam-scenarios.ipynb`.

Base image (new): Python 3.13.18, R 4.5.3, numpy 2.5.4, pandas 3.1, setuptools 84.2.1, Ubuntu 26.04.

## What changed in `Dockerfile`

- `ARG BASE_TAG=latest` before `FROM`. The shared build workflow passes `dev` for dev branch builds.
- **Boost 1.85.0 to 1.84.0** (`libboost-python`, and `libboost-headers` pinned to match). conda-forge has no `libboost-python` 1.85.0 for Python 3.13, so `conda install` failed
  with "Could not solve for environment specs". 1.84.0 is the nearest older version; 1.86+ also exist for py313 and were not tried.
- **`python3.11` to `python3.13`** in the three `COPY --from=gcam_py_dev` lines that copy the compiled Python wrapper. Left as is, Docker would have copied from a path that no longer exists.
- **`remotes` R package installed first**: `devtools::install_deps()` needs it and the new base (R 4.5) no longer ships it. Fails the build if it is not installed.
- **`pip install "setuptools<82"`** in `gcam_deploy`: the Python `gcamwrapper` (`query_library.py`) does `import pkg_resources`, which setuptools removed in version 82 (base has 84).

Unchanged and still working on the new base: building GCAM v7.1 from source (the `tbb` header patch, the Eigen download, the boost include and `libgcc_s` workarounds, `make -j 4 gcam`).

## Notebook / data path

`gcam-scenarios.ipynb`: `GCAMDATA_HOME` was `$HOME/data/gcamdata/`; it is now `<DATA_DIR>/gcamdata/` (`Sys.getenv("DATA_DIR", "/data")`).

## Open items/Notes

- [ ] Boost 1.84.0 instead of 1.85.0 for the Python wrapper: built and ran, not compared with the old image's results.
- [ ] R packages (`remotes`, `drake`, `ggplot2`, gcamwrapper's dependencies) are installed from CRAN at build time, unpinned. ggplot2 is now 4.x.
- [ ] `gcamwrapper` and `gcam-core` are pinned to the `gcam-v7.1` tag. Both builds are slow (GCAM compile is several minutes).
- [ ]  `setuptools<82` pin can be removed if use of pkg_resources is replaced with importlib.resources.files()
