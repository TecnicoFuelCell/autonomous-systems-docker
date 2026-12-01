FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Europe/Lisbon
ENV PIP_BREAK_SYSTEM_PACKAGES=1
ENV PIP_NO_CACHE_DIR=1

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
    libeigen3-dev \
    libgl1 \
    libglib2.0-0t64 \
    libgtsam-dev \
    libjpeg-dev \
    libopenblas-dev \
    libopencv-dev \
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
    usbutils \
    v4l-utils \
    vim \
    wget \
    libcurl4-openssl-dev \
    libeigen3-dev \
    libgl1 \
    libglib2.0-0t64 \
    libgtsam-dev \
    libusb-1.0-0-dev \
    nlohmann-json3-dev \
    libopencv-dev \
    cmake \
    pkg-config \
    libopenblas-dev \
    libjpeg-dev \
    zlib1g-dev \
    && locale-gen en_US en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

# apt repositories: ROS 2 and NVIDIA CUDA (sbsa = aarch64)
RUN curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
      -o /usr/share/keyrings/ros-archive-keyring.gpg && \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros2/ubuntu noble main" \
      > /etc/apt/sources.list.d/ros2.list && \
    wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/sbsa/cuda-keyring_1.1-1_all.deb \
      -O /tmp/cuda-keyring.deb && \
    dpkg -i /tmp/cuda-keyring.deb && \
    rm /tmp/cuda-keyring.deb

# NVIDIA libraries. The CUDA driver and cuDNN come from the host through the
# NVIDIA Container Runtime (`runtime: nvidia`), so no CUDA toolkit here.
# - NVPL + cuDSS: the aarch64 torch wheel fails to import without them.
# - TensorRT (trtexec, ONNX parser, Python bindings): pinned to the CUDA 13.2
#   build to match torch cu132. Must stay 10.x: Ultralytics requires <11 on
#   JetPack 7. For C++ headers add libnvinfer-dev (~3.4 GB) and friends.
ARG TENSORRT_VERSION=10.16.1.11-1+cuda13.2
RUN apt-get update && apt-get install -y --no-install-recommends \
      nvpl \
      libcudss0-cuda-13 \
      libnvinfer10=${TENSORRT_VERSION} \
      libnvinfer-plugin10=${TENSORRT_VERSION} \
      libnvonnxparsers10=${TENSORRT_VERSION} \
      libnvinfer-bin=${TENSORRT_VERSION} \
      python3-libnvinfer=${TENSORRT_VERSION} \
    && echo "/usr/lib/aarch64-linux-gnu/libcudss/13" > /etc/ld.so.conf.d/cudss.conf \
    && ldconfig \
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
      seaborn \
      tqdm \
      transforms3d

# PyTorch for JetPack 7.2 / CUDA 13.2 / Orin (sm_87), prerelease cu132 wheels
# (https://github.com/iuliaferoli/jetson-jp7.2-install). A plain PyPI torch
# imports fine but fails with "no kernel image is available" on Orin, and
# without --pre pip doesn't see the cu132 wheels. If the host CUDA version
# differs, change cu132 to match.
RUN python3 -m pip install --pre \
      torch \
      torchvision \
      --extra-index-url https://download.pytorch.org/whl/cu132

# --no-deps so Ultralytics can't replace the Jetson torch/opencv with generic
# PyPI builds. Its other deps are already installed above, except
# ultralytics-thop.
RUN python3 -m pip install --no-deps \
      ultralytics \
      ultralytics-thop

# Depth Anything 3 for the perception package, from a pinned commit (the PyPI
# release is stale).
# pycolmap has no aarch64 wheel and only the COLMAP exporter uses it, but the
# api imports that module eagerly, so a stub stands in for it.
# idna and decorator first get pip copies (--ignore-installed, see above): the
# deps need versions apt doesn't have (huggingface_hub: idna>=3.18, moviepy:
# decorator<5) and pip can't replace apt's copies.
ARG DA3_COMMIT=3d835ec1a5802d64a8b8b15f817a1ab54809bfe4
RUN python3 -m pip install --no-deps \
      "git+https://github.com/ByteDance-Seed/Depth-Anything-3@${DA3_COMMIT}" && \
    python3 -m pip install --ignore-installed idna decorator && \
    python3 -m pip install \
      "numpy==1.26.4" \
      addict \
      einops \
      evo \
      huggingface_hub \
      imageio \
      "moviepy==1.0.3" \
      omegaconf \
      plyfile \
      safetensors \
      trimesh && \
    site=$(python3 -c "import sysconfig; print(sysconfig.get_path('purelib'))") && \
    mkdir -p "$site/pycolmap" && \
    printf '%s\n' \
      'def __getattr__(name):' \
      '    raise AttributeError("pycolmap is a stub in this image (no aarch64 wheel); COLMAP export is unavailable")' \
      > "$site/pycolmap/__init__.py"

# ROS 2 goes after the heavy layers so adding a package doesn't rebuild them.
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3-colcon-common-extensions \
    python3-rosdep \
    python3-vcstool \
    ros-${ROS_DISTRO}-ament-index-cpp \
    ros-${ROS_DISTRO}-controller-manager \
    ros-${ROS_DISTRO}-compressed-depth-image-transport \
    ros-${ROS_DISTRO}-compressed-image-transport \
    ros-${ROS_DISTRO}-controller-manager \
    ros-${ROS_DISTRO}-cv-bridge \
    ros-${ROS_DISTRO}-demo-nodes-py \
    ros-${ROS_DISTRO}-example-interfaces \
    ros-${ROS_DISTRO}-geometry-msgs \
    ros-${ROS_DISTRO}-gtsam \
    ros-${ROS_DISTRO}-image-transport \
    ros-${ROS_DISTRO}-image-transport-plugins \
    ros-${ROS_DISTRO}-joint-state-publisher \
    ros-${ROS_DISTRO}-joy \
    ros-${ROS_DISTRO}-nav-msgs \
    ros-${ROS_DISTRO}-nmea-msgs \
    ros-${ROS_DISTRO}-rclcpp-components \
    ros-${ROS_DISTRO}-robot-localization \
    ros-${ROS_DISTRO}-robot-state-publisher \
    ros-${ROS_DISTRO}-ros-base \
    ros-${ROS_DISTRO}-rosbridge-server \
    ros-${ROS_DISTRO}-rqt-image-view \
    ros-${ROS_DISTRO}-rtcm-msgs \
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

# ---------------------------------------------------------------------------
# Sensor drivers built from source.#
# They are installed into /opt/sensor_ws/install instead of being vendored
# into the vehicle repository, which keeps the vehicle workspace clean.
# ---------------------------------------------------------------------------
ARG XSENS_MTI_COMMIT=6a35755f3c6e2c9091940e069ee18d6580297840
ARG UBLOX_ZEDX20D_COMMIT=3f1b485d980cd4c4cefbde34a7d6e9729fbe57fa

RUN mkdir -p /opt/sensor_ws/src \
    && git clone https://github.com/bluespace-ai/bluespace_ai_xsens_ros_mti_driver.git \
         /opt/sensor_ws/src/xsens_mti \
    && git -C /opt/sensor_ws/src/xsens_mti checkout ${XSENS_MTI_COMMIT} \
    && git clone https://github.com/MonKey-Robotics/ublox_zedx20d.git \
         /opt/sensor_ws/src/ublox_zedx20d \
    && git -C /opt/sensor_ws/src/ublox_zedx20d checkout ${UBLOX_ZEDX20D_COMMIT} \
    && . /opt/ros/${ROS_DISTRO}/setup.sh \
    && cd /opt/sensor_ws \
    && colcon build --merge-install --install-base install \
         --cmake-args -DCMAKE_BUILD_TYPE=Release \
    && rm -rf /opt/sensor_ws/src /opt/sensor_ws/build /opt/sensor_ws/log

# Make the sensor overlay available to login shells and `jetson docker enter`.
RUN printf '[[ -f /opt/sensor_ws/install/setup.bash ]] && source /opt/sensor_ws/install/setup.bash\n' \
      > /etc/profile.d/sensor_ws.sh

RUN (rosdep init || true) && rosdep update

WORKDIR $WORKSPACE

COPY .bashrc.example /etc/tfc/ros2.bashrc
RUN printf '[[ -f /etc/tfc/ros2.bashrc ]] && source /etc/tfc/ros2.bashrc\n' >> /root/.bashrc \
    && echo "source /opt/ros/${ROS_DISTRO}/setup.bash" >> /root/.bashrc

CMD ["bash", "-lc", "source /opt/ros/${ROS_DISTRO}/setup.bash && source /opt/sensor_ws/install/setup.bash && exec bash"]
