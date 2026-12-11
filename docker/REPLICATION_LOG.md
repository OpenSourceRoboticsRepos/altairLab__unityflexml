---
venue: IROS
year: 2020
repo: altairLab__unityflexml
url: https://gitlab.com/altairLab/unityflexml
commit: 30a3ba4
paper: Soft Tissue Simulation Environment to Learn Manipulation Tasks in Autonomous Robotic Surgery
languages: C# (Unity 2019.3 project; prebuilt Win64 player)
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, Dockerfile.dockerignore, docker/run_demo.sh
base_image: ubuntu:22.04 (+ winehq-stable, DXVK 2.3.1)
gpu_required: "yes"
data: bundled
demo: runs the shipped Win64 player (FleX soft-tissue scene, dVRK PSM driven by the shipped RL policy behaviour4.nn via Barracuda inference) under Wine+DXVK in Xvfb for 120 s; checks the player log and the tumour pixels in periodic screenshots
run_command: docker build -t osrr/altairlab__unityflexml:demo . && docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -v $PWD/out:/out osrr/altairlab__unityflexml:demo
result: partial
result_detail: "Main player: D3D11 on RTX 3090 via DXVK, FleX ran 120 s, 11 policy episodes, fat grasped and retracted, tumour up to 8.8% of frame, but the code's own success test ('I am done') never fired; the second build fires it 5/5 episodes but renders a broken particle scene"
fixes: run the prebuilt Windows player under Wine+DXVK (Unity Editor needs a licence, FleX plugin is Windows-only); disable the wine-mono/gecko prompts that hang wineboot; use a Wine virtual desktop (DXVK dxgi divides by zero on a bare Xvfb with 0 Hz refresh); add an NVIDIA Vulkan ICD json; strip CRLF from the Unity log
image_size: 3.95 GB
build_minutes: 8
work_minutes: 65
date: "2026-12-11"
---

## Summary

UnityFlexML is the Unity simulation environment from the IROS 2020 paper "Soft Tissue Simulation Environment to Learn
Manipulation Tasks in Autonomous Robotic Surgery" (Tagliabue, Pore, Dall'Alba et al., Altair Robotics Lab, Univ. of
Verona). NVIDIA FleX (position-based dynamics) simulates a fat layer over a kidney with a tumour, and an ML-Agents RL
agent moves a dVRK PSM to grasp the fat and retract it to expose the tumour. I identified the paper from the
README's References section, which gives this title with "IROS (2020)" and links a PDF. The repository has no
DOI. The upstream remote is **GitLab** (https://gitlab.com/altairLab/unityflexml), not GitHub.

The source can't be rebuilt in Docker: the Unity 2019.3 Editor needs a licence, and the FleX Unity plugin ships only
Windows DLLs. The repo does include prebuilt Win64 players, and they do run in Docker under Wine + DXVK (D3D11
translated to Vulkan on the RTX 3090) inside Xvfb. The main player (`UnityFlexML/dvrk-xr.exe`) renders the FleX
scene. The shipped trained policy (NNModel `behaviour 4`, run by Barracuda inference, so no training happens)
grasps the fat and lifts it, and the tumour goes from hidden to clearly exposed in the screenshots. However, the
agent's own success condition (`AmIDone()`, which logs "I am done") never fired in 11 episodes; every episode ended
at max-step. The second player (`UnityFlexML/build/`) fires "I am done" in 5/5 episodes, but it is a different,
apparently debug build: it draws FleX particles, throws a `FlexSoftSkinning` exception, and its scene doesn't match
the paper figure. Hence **partial**.

## Repository

- A single commit (30a3ba4, "Update README.md", 2020-11-30). It is a full Unity project, 699 MB including
  `Library/` caches, and contains one scene: `Assets/Scenes/SceneFatKidney.unity`.
- Scripts: `Assets/Scripts/AgentScript.cs` (Agent, reward, `AmIDone`), `DvrkAcademy.cs`, `HeuristicLogic.cs`,
  `CompleteTaskLogic.cs`. Trained policies are in `Assets/TFModel/*.nn` and demonstrations in
  `Assets/Demonstrations/*.demo`.
- FleX plugin: `Assets/NVIDIA/Flex` (Windows DLLs). `FLEX_CUDA` isn't defined, so the build uses the D3D11
  compute backend (confirmed from the DLL names inside the player's `Assembly-CSharp.dll`).
- Prebuilt players: `UnityFlexML/dvrk-xr.exe` + `dvrk-xr_Data` (product "LCSR/dvrk-xr", Unity 2019.3.0a11) and
  `UnityFlexML/build/` (same exe, different `Assembly-CSharp.dll`). `build_Data/` is an orphan Linux data folder
  with no executable.
- Upstream README: open the project in Unity 2019.3 on Windows 10 and press Play to run a sample trajectory.

## Steps

1. Inspected the repo. Since the Editor is licensed and FleX is Windows-only, the only way to run it is the shipped
   Win64 player. Checked the player assembly: it binds `NvFlexReleaseD3D_x64` (D3D11 backend, not CUDA), so
   Wine + DXVK on the NVIDIA Vulkan driver is a viable path.
2. Wrote the `Dockerfile` (ubuntu:22.04, winehq-stable, DXVK 2.3.1 copied into the prefix, Xvfb, ImageMagick). It
   copies only the two players and uses `Dockerfile.dockerignore` to keep `Library/` out of the context. The first
   build hung at `wineboot --init` because of the wine-mono/gecko install prompts; fixed with
   `WINEDLLOVERRIDES="mscoree,mshtml="` during prefix creation. The image built in about 8 minutes (3.95 GB).
3. First run: Unity created the D3D11 device on the RTX 3090 through DXVK
   (`Renderer: NVIDIA GeForce RTX 3090`, `Direct3D 11.0 [level 11.1]`), then crashed with
   `wine: Unhandled division by zero at address ... (dxgi)` right after
   `DXGI: Failed to parse display metadata`. The refresh rate on a bare Xvfb screen is 0. Fixed by running the
   player inside a Wine virtual desktop (`wine explorer /desktop=unity,1024x576 dvrk-xr.exe`).
4. Second run: the scene ran and the screenshots show the deformable fat being lifted by the PSM tool off the
   kidney, exposing the green tumour. The player log contains FleX actor messages every step
   (`GraspFat active ...`, `relgrasp ...`) but never "I am done". I disassembled the player's
   `Assembly-CSharp.dll` with `ikdasm` (mono:6 image) to confirm that "I am done" is logged when `AmIDone()` is true
   (fat grasped and end-effector within 0.2 of the target top point). The episode resets observed come from
   `maxStep`, not from success.
5. `docker/run_demo.sh` takes a screenshot at 3 s and then every 10 s. It measures the fraction of tumour-green
   pixels in each screenshot, counts FleX updates, grasp state, episode resets (`relgrasp` False->True) and
   "I am done" events, and prints `[demo] RESULT`. PASS requires no crash, FleX updates, the fat grasped, at least
   one episode, and more than 0.5% tumour pixels in some screenshot. The Unity log is CRLF, which broke the first
   episode counter, so the script now strips the CRs.
6. Tried the second player (`PLAYER_DIR=/app/player_build`). It throws
   `IndexOutOfRangeException at NVIDIA.Flex.FlexSoftSkinning.BuildSkinningInfo`, then renders raw FleX particles
   with no skinned fat mesh, but the agent logs "I am done" at the end of each of 5 episodes in 70 s.

## Result

Default run (`/app/player`, 120 s):

```
[demo] player dir: /app/player, duration: 120s
	deviceName         = NVIDIA GeForce RTX 3090
    Renderer: NVIDIA GeForce RTX 3090 (ID=0x73df)
    Version:  Direct3D 11.0 [level 11.1]
Initialize engine version: 2019.3.0a11 (6fa9444d8a5d)
[demo] FleX actor updates: 23161; updates with fat grasped: 21147; episode resets (max-step): 11; success events ('I am done'): 0; crashes: 0
[demo] screen_003s.png tumour visible: 0.00% of frame      (loading screen)
[demo] screen_010s.png tumour visible: 3.61% of frame
[demo] screen_020s.png tumour visible: 5.66% of frame
...
[demo] screen_080s.png tumour visible: 8.76% of frame
...
[demo] screen_110s.png tumour visible: 3.99% of frame
[demo] RESULT: PASS (FleX scene ran, policy grasped and retracted fat, tumour exposed up to 8.76041% of frame)
```

In the screenshots, at 10 s the yellow fat almost covers the green tumour on the red kidney. From 20 to 110 s the
PSM tip holds the fat lifted and folded back, and the tumour is largely exposed (8.8% of the frame at 80 s).

Second build (`PLAYER_DIR=/app/player_build`, 70 s): `episode resets: 5; success events ('I am done'): 5`, with one
`IndexOutOfRangeException` in `FlexSoftSkinning` and particle-only rendering (tumour pixels about 1.2%).

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/altairLab__unityflexml.git
cd altairLab__unityflexml
docker build --progress=plain -t osrr/altairlab__unityflexml:demo .
mkdir -p out
docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all --name osrr_unityflexml \
    -v $PWD/out:/out osrr/altairlab__unityflexml:demo
# out/player.log (Unity log), out/screen_*.png, out/wine.log
# variants: -e DEMO_SECONDS=300  -e SHOT_EVERY=5  -e PLAYER_DIR=/app/player_build
```

This needs an NVIDIA GPU with a Vulkan-capable driver and the NVIDIA container toolkit
(`NVIDIA_DRIVER_CAPABILITIES=all` exposes the Vulkan/GLX libraries).

## Limitations / notes

- The C# sources are never compiled. The demo runs the authors' prebuilt binaries, which may not match the
  committed sources exactly: for example, the source logs "I AM DONE AT Iteration", the binary logs "I am done".
  Rebuilding needs the licensed Unity 2019.3 Editor on Windows.
- No training is run. The policy is the shipped `behaviour 4` NNModel, run by Barracuda inference inside the player.
  The ML-Agents Python trainer isn't in the repo.
- The paper's quantitative results (success rates, sim-to-real comparison) are not reproduced. With the main
  player, the agent visibly retracts the fat, but its in-code success test never triggers within an episode.
- There is no CPU-only path: FleX needs D3D11 compute on a GPU, provided here through DXVK/Vulkan.
- `boot.config` enables VR (Oculus). The plugin fails to load ("Oculus Plugin could not be loaded.") and the player
  falls back to the desktop window. Audio falls back to FMOD's emulated output.
- The upstream is on GitLab; the README video is https://www.youtube.com/embed/kB82_3v9P3I.
