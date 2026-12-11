# CLAUDE.md

## What this is

UnityFlexML (Tagliabue, Pore, Dall'Alba et al., "Soft Tissue Simulation Environment to
Learn Manipulation Tasks in Autonomous Robotic Surgery", IROS 2020, Altair Robotics Lab, Univ. of Verona): a
Unity 2019.3 scene in which NVIDIA FleX (position-based dynamics) simulates soft tissues (fat layer, kidney, tumour)
and a dVRK PSM is controlled by a Unity ML-Agents (0.x, Brain assets) agent trained with RL to grasp the fat and
retract it to expose the tumour. The repo is a full Unity project, including Library/ caches and prebuilt
Windows players. Upstream remote: https://gitlab.com/altairLab/unityflexml (single commit).

## Layout

- `UnityFlexML/Assets/Scenes/SceneFatKidney.unity` - the only scene (binary-serialized, Unity 2019.3.0a11).
- `UnityFlexML/Assets/Scripts/` - `AgentScript.cs` (ML-Agents Agent: observations, actions = PSM end-effector
  deltas, reward from distance to the fat "top point", `AmIDone()` = fat grasped and EE within 0.2 of the target),
  `DvrkAcademy.cs` (Academy, optional CSV dataset dump), `HeuristicLogic.cs`/`CompleteTaskLogic.cs` (scripted
  policies), `UnityToRos.cs` (TCP bridge, unused here).
- `UnityFlexML/Assets/Brain/` (Learning/Heuristic brain assets), `Assets/TFModel/*.nn` (trained Barracuda policies),
  `Assets/Demonstrations/*.demo` (imitation data), `Assets/ML-Agents/` (ML-Agents C# SDK), `Assets/NVIDIA/Flex/`
  (NVIDIA FleX Unity plugin, Windows DLLs only; `FLEX_CUDA` not defined so the D3D11 compute backend is used),
  `Assets/dvrk/` (dVRK PSM/MTM URDF models and scripts).
- `UnityFlexML/dvrk-xr.exe` + `dvrk-xr_Data/` + `UnityPlayer.dll` + `MonoBleedingEdge/` - prebuilt Win64 player of
  the scene (uses NNModel "behaviour 4" through Barracuda inference). `UnityFlexML/build/` holds a second, slightly
  different Win64 build of the same scene; `build_Data/` is an orphan Linux data folder (no executable).
- `Library/`, `obj/`, `*.csproj`, `*.sln` - Unity/IDE caches checked in by mistake.

## Build / run (upstream)

Open `UnityFlexML/` with Unity 2019.3 (Windows, Visual Studio 2017) and press Play, or run `dvrk-xr.exe` on Windows.
Training used the ML-Agents Python trainer (not included; out of scope for replication).

## Docker (replication)

The Unity Editor needs a licence and the FleX plugin is Windows-only, so the replication runs the shipped Windows
player under Wine + DXVK (D3D11 -> Vulkan on the NVIDIA GPU) in Xvfb.

- `Dockerfile` (ubuntu:22.04 + winehq-stable + DXVK 2.3.1 + Xvfb + ImageMagick): copies only the two prebuilt
  players to `/app/player` and `/app/player_build`; writes an NVIDIA Vulkan ICD json.
  `Dockerfile.dockerignore` keeps the 700 MB Library/ out of the build context.
- `docker/run_demo.sh` (default CMD): starts Xvfb, runs `wine explorer /desktop=unity,1024x576 dvrk-xr.exe
  -force-d3d11 -logFile /out/player.log` for `DEMO_SECONDS` (default 120), grabs a screenshot every `SHOT_EVERY` s,
  then reports FleX actor updates, grasp state, episode resets, the share of tumour (green) pixels per screenshot and
  `[demo] RESULT: PASS|FAIL`. `PLAYER_DIR=/app/player_build` selects the second build.
- The Wine virtual desktop is required: on a bare Xvfb DXVK's dxgi crashes with a division by zero (refresh rate 0).

```bash
docker build --progress=plain -t osrr/altairlab__unityflexml:demo .
docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all --name osrr_unityflexml \
    -v $PWD/out:/out osrr/altairlab__unityflexml:demo          # out/player.log, out/screen_*.png
```

GPU (Vulkan) is required; there is no CPU path (FleX needs D3D11 compute on a real GPU).
