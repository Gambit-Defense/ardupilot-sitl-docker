FROM ubuntu:20.04

ARG VERSION_TAG=ArduPilot-4.6

# Install git 
RUN apt-get update && apt-get install -y git; git config --global url."https://github.com/".insteadOf git://github.com/

# Trick to get apt-get to not prompt for timezone in tzdata
ENV DEBIAN_FRONTEND=noninteractive
RUN ln -fs /usr/share/zoneinfo/Etc/UTC /etc/localtime

# Need sudo and lsb-release for the installation prerequisites
RUN apt-get install -y sudo lsb-release tzdata

# Create the user and add to sudo group
RUN useradd --create-home --shell /bin/bash atlas \
 && usermod -aG sudo atlas \
 && echo 'atlas ALL=(ALL) NOPASSWD:ALL' >> /etc/sudoers

# Trick to get keyboard selection to not come up
RUN echo 'keyboard-configuration  keyboard-configuration/layoutcode select us' | sudo debconf-set-selections && \
echo 'keyboard-configuration  keyboard-configuration/modelcode select pc105' | sudo debconf-set-selections && \
sudo apt-get install keyboard-configuration -y

USER atlas
WORKDIR /home/atlas

# Clone ArduPilot from GitHub
RUN git clone https://github.com/ArduPilot/ardupilot.git ardupilot
WORKDIR /home/atlas/ardupilot

# Checkout the desired version
RUN git checkout ${VERSION_TAG}

# Now start build instructions from http://ardupilot.org/dev/docs/setting-up-sitl-on-linux.html
RUN git submodule update --init --recursive

# Upgrade pip before running the ArduPilot prereqs script. Ubuntu 20.04 ships
# pip 20.0.2, which crashes on PyPI listings that include non-PEP-440 versions
# (packaging.version.InvalidVersion: '1.0.3.linux-x86_64'). Pip >= 23 skips them.
RUN sudo apt-get update && sudo apt-get install -y python3-pip \
 && python3 -m pip install --user --upgrade "pip>=23.1"
ENV PATH="/home/atlas/.local/bin:${PATH}"

# Focal's Python 3.8 cannot compile recent lxml sources. Use the newest
# compatible wheel for this architecture, including on ARM64.
RUN PIP_ONLY_BINARY=lxml USER=atlas DEBIAN_FRONTEND=noninteractive \
    Tools/environment_install/install-prereqs-ubuntu.sh -y \
 && python3 -c "from lxml import etree"

# Continue build instructions from https://github.com/ArduPilot/ardupilot/blob/master/BUILD.md
RUN ./waf distclean
RUN ./waf configure --board sitl
RUN ./waf copter
RUN ./waf rover 
RUN ./waf plane
RUN ./waf sub

# TCP 5760 is what the sim exposes by default
EXPOSE 5760/tcp

# Default variables for simulator
ENV INSTANCE=0
ENV LAT=41.85168964779279
ENV LON=-87.82930967212852
ENV ALT=14
ENV DIR=90
ENV MODEL=+
ENV SPEEDUP=1
ENV VEHICLE=ArduCopter
ENV COUNT=1
ENV VEHICLE_TYPE=copter
ENV OFFSET=10

# Install mavproxy
RUN python3 -m pip install PyYAML mavproxy --user
ENV PATH="${PATH}:/home/atlas/.local/bin"

# Add entrypoint script
COPY copter-frame.json /usr/local/share/ardupilot/copter-frame.json
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN sudo chmod +x /usr/local/bin/entrypoint.sh

# Drop the default ENTRYPOINT, and use our script instead
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"] 
