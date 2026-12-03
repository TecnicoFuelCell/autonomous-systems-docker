FROM ubuntu:24.04

SHELL ["/bin/bash", "-c"]

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Europe/Lisbon
ENV PIP_BREAK_SYSTEM_PACKAGES=1
ENV PIP_NO_CACHE_DIR=1

# desktop: the NVIDIA Container Toolkit (`docker run --gpus all`) only mounts
# compute libraries by default; "all" also exposes OpenGL/EGL for Gazebo/RViz.
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=all

ARG ROS_DISTRO=jazzy
ENV ROS_DISTRO=${ROS_DISTRO}
ARG WORKSPACE=/workspace

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash-completion \
    bluez \
    build-essential \
    ca-certificates \
    cmake \
    curl \
    evtest \
    git \
    gnupg \
    joystick \
    libboost-all-dev \
    libegl1 \
    libeigen3-dev \
    libgl1 \
    libglib2.0-0t64 \
    libglvnd0 \
    libglx0 \
    libgtsam-dev \
    libjpeg-dev \
    libopenblas-dev \
    libopencv-dev \
    libtbb-dev \
    locales \
    lsb-release \
    lsof \
    nano \
    nlohmann-json3-dev \
    pkg-config \
    psmisc \
    python3 \
    python3-dev \
    python3-evdev \
    python3-matplotlib \
    python3-opencv \
    python3-pil \
    python3-pil.imagetk \
    python3-pip \
    python3-psutil \
    python3-requests \
    python3-scipy \
    python3-tk \
    python3-venv \
    python3-yaml \
    tmux \
    tzdata \
    unzip \
    usbutils \
    v4l-utils \
    vim \
    wget \
    zlib1g-dev \
    && locale-gen en_US en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

# apt repositories: ROS 2 and NVIDIA CUDA (desktop: x86_64 instead of sbsa)
RUN curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
      -o /usr/share/keyrings/ros-archive-keyring.gpg && \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros2/ubuntu noble main" \
      > /etc/apt/sources.list.d/ros2.list && \
    wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb \
      -O /tmp/cuda-keyring.deb && \
    dpkg -i /tmp/cuda-keyring.deb && \
    rm /tmp/cuda-keyring.deb

# NVIDIA libraries. The CUDA driver comes from the host through the NVIDIA
# Container Toolkit (`--gpus all`); the CUDA runtime and cuDNN come bundled in
# the torch wheels below, so no CUDA toolkit here.
# - desktop: no NVPL / cuDSS. NVPL is ARM-only and only the aarch64 torch wheel
#   needs them.
# - TensorRT (trtexec, ONNX parser, Python bindings): same version as the
#   jetson branch. Must stay 10.x: Ultralytics requires <11. For C++ headers add
#   libnvinfer-dev and friends.
ARG TENSORRT_VERSION=10.16.1.11-1+cuda13.2
RUN apt-get update && apt-get install -y --no-install-recommends \
      libnvinfer10=${TENSORRT_VERSION} \
      libnvinfer-plugin10=${TENSORRT_VERSION} \
      libnvonnxparsers10=${TENSORRT_VERSION} \
      libnvinfer-bin=${TENSORRT_VERSION} \
      python3-libnvinfer=${TENSORRT_VERSION} \
    && rm -rf /var/lib/apt/lists/*

# NumPy must stay 1.x: apt's OpenCV/SciPy and ROS cv_bridge are built against
# it and NumPy 2 breaks the camera publisher. Pinning it in this command stops
# the other packages from upgrading it. bezier is --no-deps for the same reason.
# --ignore-installed: pip can't uninstall apt's python3-numpy (no RECORD file).
RUN python3 -m pip install --no-deps bezier==2024.6.20 && \
    python3 -m pip install --ignore-installed \
      "numpy==1.26.4" \
      casadi \
      onnx \
      onnxslim \
      pandas \
      polars \
      py-cpuinfo \
      pyserial \
      rosbags \
      seaborn \
      tqdm \
      transforms3d

# desktop: stable x86_64 CUDA wheels instead of the Jetson-specific prerelease
# cu132 build. CUDA 13 wheels need host driver >= 580 and a Turing (RTX 20xx /
# GTX 16xx) or newer GPU. For older drivers/GPUs build with
# --build-arg TORCH_CUDA=cu126; for no GPU use TORCH_CUDA=cpu.
ARG TORCH_CUDA=cu130
RUN python3 -m pip install \
      torch \
      torchvision \
      --index-url https://download.pytorch.org/whl/${TORCH_CUDA}

# --no-deps so Ultralytics can't replace the CUDA torch / apt opencv with
# generic PyPI builds (opencv-python would also pull NumPy 2). Its other deps
# are already installed above, except ultralytics-thop.
RUN python3 -m pip install --no-deps \
      ultralytics \
      ultralytics-thop

# ROS 2 goes after the heavy layers so adding a package doesn't rebuild them.
# desktop: ros-desktop (rqt tools, demos; what the previous osrf/ros:jazzy-desktop
# base image provided) and rosbridge-suite on top of the jetson list.
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3-colcon-common-extensions \
    python3-rosdep \
    python3-vcstool \
    ros-${ROS_DISTRO}-compressed-depth-image-transport \
    ros-${ROS_DISTRO}-compressed-image-transport \
    ros-${ROS_DISTRO}-controller-manager \
    ros-${ROS_DISTRO}-cv-bridge \
    ros-${ROS_DISTRO}-demo-nodes-py \
    ros-${ROS_DISTRO}-desktop \
    ros-${ROS_DISTRO}-example-interfaces \
    ros-${ROS_DISTRO}-geometry-msgs \
    ros-${ROS_DISTRO}-gtsam \
    ros-${ROS_DISTRO}-image-transport \
    ros-${ROS_DISTRO}-image-transport-plugins \
    ros-${ROS_DISTRO}-joint-state-publisher \
    ros-${ROS_DISTRO}-joy \
    ros-${ROS_DISTRO}-nav-msgs \
    ros-${ROS_DISTRO}-nmea-msgs \
    ros-${ROS_DISTRO}-robot-localization \
    ros-${ROS_DISTRO}-robot-state-publisher \
    ros-${ROS_DISTRO}-ros-base \
    ros-${ROS_DISTRO}-rosbridge-server \
    ros-${ROS_DISTRO}-rosbridge-suite \
    ros-${ROS_DISTRO}-rqt-image-view \
    ros-${ROS_DISTRO}-rviz2 \
    ros-${ROS_DISTRO}-sensor-msgs \
    ros-${ROS_DISTRO}-std-msgs \
    ros-${ROS_DISTRO}-teleop-twist-keyboard \
    ros-${ROS_DISTRO}-tf2 \
    ros-${ROS_DISTRO}-tf2-geometry-msgs \
    ros-${ROS_DISTRO}-tf2-ros \
    ros-${ROS_DISTRO}-theora-image-transport \
    ros-${ROS_DISTRO}-vision-opencv \
    ros-${ROS_DISTRO}-visualization-msgs \
    ros-${ROS_DISTRO}-xacro \
    ros-${ROS_DISTRO}-yaml-cpp-vendor \
    # Simulation: Gazebo Harmonic + ros2_control
    mesa-utils \
    ros-${ROS_DISTRO}-gz-ros2-control \
    ros-${ROS_DISTRO}-ros-gz \
    ros-${ROS_DISTRO}-ros2-control \
    ros-${ROS_DISTRO}-ros2-controllers \
    && rm -rf /var/lib/apt/lists/*

RUN (rosdep init || true) && rosdep update

WORKDIR $WORKSPACE

COPY .bashrc.example /etc/tfc/ros2.bashrc
RUN echo "source /opt/ros/${ROS_DISTRO}/setup.bash" >> /root/.bashrc \
    && printf '[[ -f /etc/tfc/ros2.bashrc ]] && source /etc/tfc/ros2.bashrc\n' >> /root/.bashrc

# desktop: sources ROS and the mounted workspace for non-interactive commands
# too (`docker run <image> ros2 launch ...`).
RUN printf '#!/bin/bash\nset -e\nsource /opt/ros/%s/setup.bash\nif [ -f %s/install/setup.bash ]; then\n    source %s/install/setup.bash\nfi\nexec "$@"\n' \
      "${ROS_DISTRO}" "${WORKSPACE}" "${WORKSPACE}" > /ros_entrypoint.sh \
    && chmod +x /ros_entrypoint.sh

ENTRYPOINT ["/ros_entrypoint.sh"]
CMD ["bash"]
