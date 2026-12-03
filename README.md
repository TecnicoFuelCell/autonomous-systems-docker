# Desktop environment

This dockerfile replicates the Jetson environment (`jetson` branch) on an x86_64 computer with an Nvidia graphics card: ROS 2 Jazzy, GTSAM, CUDA PyTorch, TensorRT, Ultralytics and the same Python/ROS packages. The Dockerfile mirrors the Jetson one layer by layer; x86-specific differences are marked with `desktop:` comments, so keep both in sync when adding dependencies. It also includes Gazebo Harmonic and ros2_control, so it can run the simulation (`autonomous-systems-simulation`) as well as the core.

The container is managed with the same `jetson` command as on the Jetson, so the commands are identical on both.

## Requirements

- Native Linux installation (e.g. Ubuntu 24.04)
- [Docker Engine](https://docs.docker.com/engine/install/) with the `docker compose` plugin, and your user in the `docker` group
- Minimum 40Gb free storage space
- Mininum 8GB RAM
- Nvidia graphics card (Turing / RTX 20xx / GTX 16xx or newer) with driver >= 580 and the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html), registered as a Docker runtime:
  ```sh
  sudo nvidia-ctk runtime configure --runtime=docker
  sudo systemctl restart docker
  ```
  - Older GPU or driver: build with `TORCH_CUDA=cu126 jetson docker up --build` (TensorRT may not work)
  - No Nvidia GPU: remove `runtime: nvidia` from `docker-compose.yml` and build with `TORCH_CUDA=cpu jetson docker up --build`
- `xauth` for GUI forwarding on Linux (`sudo apt install xauth`)

## Setup (once)

Clone the TFC repositories side by side, e.g. in `~/TFC`:

```sh
mkdir -p ~/TFC && cd ~/TFC
git clone -b desktop <url-of-autonomous-systems-docker>
git clone --recurse-submodules <url-of-autonomous-systems-vehicle>
```

Then put `jetson` on your PATH (asks for `sudo` to create `/usr/local/bin/jetson`):

```sh
~/TFC/autonomous-systems-docker/jetson bootstrap
```

No other configuration is needed: the directory containing `autonomous-systems-docker` is taken as the repositories directory, and `autonomous-systems-vehicle` in it is mounted at `/workspace`, as on the Jetson. To use other locations, export them in your `~/.bashrc`:

```sh
export TFC_REPOSITORIES_DIR=~/somewhere/else              # where the repos are cloned
export TFC_WS="$TFC_REPOSITORIES_DIR/autonomous-systems-vehicle"   # workspace mounted at /workspace
```

## Usage

Same commands as on the Jetson:

```sh
jetson docker up --build          # build + start (first run, takes a while)
jetson docker up                  # subsequent runs
jetson docker enter               # enter (X11 forwarded when DISPLAY is set)
jetson docker stop                # stop, keep the container
jetson docker down                # stop and remove the container
jetson docker rm                  # force-remove the container
jetson docker ps                  # status
jetson docker logs                # tail logs
jetson env                        # print the TFC_* variables
```

The container restarts automatically with Docker until you run `jetson docker stop` or `jetson docker down`.

Inside the container, `python3 -c "import torch; print(torch.cuda.is_available())"` should print `True`. The same ROS 2 helpers as on the Jetson are available: `ros_build`, `ros_source`, `ros_clean`, `ros_launch`, `foxglove_launch`, `rviz`, `pipeline_with_logs`, `car_with_logs` (see `.bashrc.example`).

### Another workspace (e.g. the simulation)

Create an env file with your overrides and pass it with `--member`. Give it its own container name so it doesn't replace the default one:

```sh
mkdir -p ~/.config/tfc
cat > ~/.config/tfc/sim.env <<'EOF'
TFC_WS="${TFC_REPOSITORIES_DIR}/autonomous-systems-simulation"
TFC_PROJECT=tfc-sim
TFC_CONTAINER_NAME=tfc-sim
EOF
jetson --member ~/.config/tfc/sim.env docker up
jetson --member ~/.config/tfc/sim.env docker enter
```
