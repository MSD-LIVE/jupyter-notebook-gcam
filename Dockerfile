# BASE_TAG: 'latest' for main builds, 'dev' for dev builds (passed by the shared build workflow)
ARG BASE_TAG=latest
FROM ghcr.io/msd-live/jupyter/datascience-notebook:${BASE_TAG} AS gcam_dev
RUN git clone --depth 1 --branch gcam-v7.1 https://github.com/JGCRI/gcam-core.git /home/jovyan/gcam-core
RUN cd /home/jovyan/gcam-core && \
    git submodule update --init cvs/objects/climate/source/hector
# Pin gcamwrapper to gcam-v7.1 to match gcam-core v7.1. Using --branch main pulls v8.x+
# which introduces NationalAccount::getNationalAccount() — an API that does not exist in
# gcam-core v7.1 — causing a compile error in src/query_processor_base.cpp.
RUN git clone --depth 1 --branch gcam-v7.1 https://github.com/JGCRI/gcamwrapper.git /home/jovyan/gcamwrapper
# Boost 1.84.0 (was 1.85.0): conda-forge has no libboost-python 1.85.0 build for Python 3.13. 1.84.0 is the nearest older version
# (1.86+ also exist for py313 but were not tried). Use the same version for headers and libboost-python.
RUN conda install -y 'tbb-devel<=2021.11' libboost-headers=1.84.0
RUN sed -i 's/task\* next_offloaded/tbb::task* next_offloaded/' /opt/conda/include/tbb/task.h
RUN cd /opt/conda/include && \
    wget https://gitlab.com/libeigen/eigen/-/archive/3.4.0/eigen-3.4.0.tar.gz -O - | \
    tar -xz
RUN wget https://github.com/JGCRI/modelinterface/releases/download/v5.4/jars.zip && \
    unzip jars.zip -d /opt/conda/lib/ && \
    rm jars.zip
ENV CXX='x86_64-conda-linux-gnu-g++ -fPIC' \
    CC='x86_64-conda-linux-gnu-gcc' \
    EIGEN_INCLUDE=/opt/conda/include/eigen-3.4.0 \
    BOOST_INCLUDE=/opt/conda/include \
    BOOST_LIB=/opt/conda/lib \
    TBB_INCLUDE=/opt/conda/include \
    TBB_LIB=/opt/conda/lib \
    JARS_LIB=/opt/conda/lib/jars/* \
    JAVA_INCLUDE=/opt/conda/lib/jvm/include \
    JAVA_LIB=/opt/conda/lib/jvm/lib/server \
    CXXEXTRA=-fPIC \
    CCEXTRA=-fPIC \
    HAVE_JAVA=0
RUN sed -i 's/HAVE_JAVA = 1/HAVE_JAVA = 0/' /home/jovyan/gcam-core/cvs/objects/build/linux/configure.gcam
# Fix missing boost headers: "error: 'disable_if' in namespace 'boost' does not name a template type"
RUN sed -i '1i #include <boost/core/enable_if.hpp>' /home/jovyan/gcam-core/cvs/objects/util/base/include/xml_parse_helper.h
# Fix linker glibc mismatch: "/opt/conda/lib/libgcc_s.so: undefined reference to 'memcpy@GLIBC_2.14'"
RUN rm -f /opt/conda/lib/libgcc_s.so*
#USER root
RUN cd /home/jovyan/gcam-core && \
    make -j 4 gcam
ENV GCAM_INCLUDE=/home/jovyan/gcam-core/cvs/objects \
    GCAM_LIB=/home/jovyan/gcam-core/cvs/objects/build/linux


FROM gcam_dev AS gcam_r_dev
# devtools::install_deps() needs the remotes package, which the 6.1.1 base (R 4.5) no longer ships
RUN Rscript -e "install.packages('remotes', repos='https://cloud.r-project.org')" && \
    Rscript -e "stopifnot(requireNamespace('remotes', quietly=TRUE))"
RUN cd /home/jovyan/gcamwrapper && \
    Rscript -e "devtools::install_deps()"
RUN Rscript -e "devtools::install_cran('ggplot2')"
RUN cd /home/jovyan/gcamwrapper && \
    Rscript -e "devtools::install()" && \
    Rscript -e "install.packages('drake', repos='https://cloud.r-project.org')"


FROM gcam_dev AS gcam_py_dev
RUN conda install libboost-python=1.84.0
RUN sed -i "s/, 'tbbmalloc_proxy'//" /home/jovyan/gcamwrapper/setup.py
ENV CC='x86_64-conda-linux-gnu-g++'
RUN cd /home/jovyan/gcamwrapper && \
    pip install .

FROM ghcr.io/msd-live/jupyter/datascience-notebook:${BASE_TAG} AS gcam_deploy
RUN conda install -y 'tbb-devel<=2021.11' libboost-python=1.84.0 pandas
RUN pip install matplotlib
# gcamwrapper's query_library.py does `import pkg_resources`, which setuptools removed in version 82 (the 6.1.1 base ships 84)
RUN pip install "setuptools<82"
COPY --from=gcam_r_dev /opt/conda/lib/R/library /opt/conda/lib/R/library
COPY --from=gcam_py_dev /opt/conda/lib/python3.13/site-packages/gcam*.so /opt/conda/lib/python3.13/site-packages/
COPY --from=gcam_py_dev /opt/conda/lib/python3.13/site-packages/gcamwrapper /opt/conda/lib/python3.13/site-packages/gcamwrapper
COPY --from=gcam_py_dev /opt/conda/lib/python3.13/site-packages/gcamwrapper-0.1.0.dist-info /opt/conda/lib/python3.13/site-packages/gcamwrapper-0.1.0.dist-info
RUN apt-get -y update && apt-get install -y openjdk-11-jdk-headless openjdk-11-jre-headless
RUN mkdir -p /data && ln -s /data $HOME/data
COPY notebooks /home/jovyan/notebooks
