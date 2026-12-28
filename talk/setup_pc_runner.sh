#!/usr/bin/env bash
# GroundTalk + GroundStudioMobile — 1-Click Linux / WSL2 Self-Hosted GitHub Runner Installer
# Zero GitHub Actions minutes consumed ($0 unlimited private builds, ~40s incremental builds!)
#
# Usage:
#   bash setup_pc_runner.sh "<GROUNDTALK_REG_TOKEN>" "<GROUND_STUDIO_MOBILE_REG_TOKEN>"
set -euo pipefail

GT_TOKEN="${1:-}"
GSM_TOKEN="${2:-}"
if [ -z "$GT_TOKEN" ] || [ -z "$GSM_TOKEN" ]; then
  echo "Usage: bash setup_pc_runner.sh <GROUNDTALK_REG_TOKEN> <GROUND_STUDIO_MOBILE_REG_TOKEN>"
  exit 1
fi

RUNNER_ROOT="$HOME/gs-runners"
ANDROID_SDK="$HOME/android-sdk"
RUNNER_NAME="$(hostname)-pc"

echo "=== [1/5] Installing build dependencies (gcc, patchelf, python3, jdk17, node, gh) ==="
sudo apt-get update -qq
sudo apt-get install -y -qq \
  git curl wget unzip jq tar xz-utils ca-certificates \
  build-essential patchelf python3 python3-pip \
  openjdk-17-jdk-headless nodejs npm

if ! command -v gh >/dev/null 2>&1; then
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -qq
  sudo apt-get install -y -qq gh
fi

echo "=== [2/5] Installing Android SDK 35 + NDK 26.3 + CMake 3.22 (cached once at $ANDROID_SDK) ==="
mkdir -p "$ANDROID_SDK/cmdline-tools"
if [ ! -x "$ANDROID_SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
  TMP_ZIP="/tmp/android-cmdline-tools.zip"
  curl -fSL "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" -o "$TMP_ZIP"
  rm -rf "$ANDROID_SDK/cmdline-tools/tmp_extract"
  unzip -q "$TMP_ZIP" -d "$ANDROID_SDK/cmdline-tools/tmp_extract"
  rm -rf "$ANDROID_SDK/cmdline-tools/latest"
  mv "$ANDROID_SDK/cmdline-tools/tmp_extract/cmdline-tools" "$ANDROID_SDK/cmdline-tools/latest"
  rm -rf "$ANDROID_SDK/cmdline-tools/tmp_extract" "$TMP_ZIP"
fi
export ANDROID_HOME="$ANDROID_SDK"
export PATH="$ANDROID_SDK/cmdline-tools/latest/bin:$ANDROID_SDK/platform-tools:$PATH"
yes | sdkmanager --sdk_root="$ANDROID_SDK" --licenses >/dev/null 2>&1 || true
sdkmanager --sdk_root="$ANDROID_SDK" \
  "platform-tools" \
  "platforms;android-35" \
  "build-tools;35.0.0" \
  "cmake;3.22.1" \
  "ndk;26.3.11579264"

if ! grep -q 'ANDROID_HOME=' "$HOME/.bashrc" 2>/dev/null; then
  printf '\nexport ANDROID_HOME="%s"\nexport PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"\n' "$ANDROID_SDK" >> "$HOME/.bashrc"
fi

echo "=== [3/5] Downloading latest GitHub Actions Linux x64 runner ==="
mkdir -p "$RUNNER_ROOT"
ARCH="$(uname -m)"
if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
  GH_ARCH="arm64"
else
  GH_ARCH="x64"
fi
RUNNER_VER="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r '.tag_name' | sed 's/^v//')"
RUNNER_TGZ="$RUNNER_ROOT/actions-runner-linux-${GH_ARCH}-${RUNNER_VER}.tar.gz"
if [ ! -f "$RUNNER_TGZ" ]; then
  curl -fSL "https://github.com/actions/runner/releases/download/v${RUNNER_VER}/actions-runner-linux-${GH_ARCH}-${RUNNER_VER}.tar.gz" -o "$RUNNER_TGZ"
fi

setup_one_runner() {
  local NAME="$1"
  local REPO_URL="$2"
  local REG_TOKEN="$3"
  local DIR="$RUNNER_ROOT/$NAME"
  echo "=== [4/5] Configuring runner '$NAME' -> $REPO_URL ==="
  mkdir -p "$DIR"
  if [ ! -f "$DIR/config.sh" ]; then
    tar -xzf "$RUNNER_TGZ" -C "$DIR"
  fi
  cd "$DIR"
  if [ -f ".runner" ]; then
    ./config.sh remove --token "$REG_TOKEN" >/dev/null 2>&1 || true
  fi
  ./config.sh \
    --url "$REPO_URL" \
    --token "$REG_TOKEN" \
    --name "${RUNNER_NAME}-${NAME}" \
    --labels "self-hosted,linux,${GH_ARCH},groundtalk-pc" \
    --work "_work" \
    --unattended \
    --replace
  cat > "$DIR/.env" <<ENVEOF
ANDROID_HOME=$ANDROID_SDK
ANDROID_SDK_ROOT=$ANDROID_SDK
JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENVEOF
}

setup_one_runner "groundtalk" "https://github.com/HoyongNa/GroundTalk" "$GT_TOKEN"
setup_one_runner "ground_studio_mobile" "https://github.com/HoyongNa/ground_studio_mobile" "$GSM_TOKEN"

echo "=== [5/5] Starting both runners (auto-restart helper at $RUNNER_ROOT/start_runners.sh) ==="
cat > "$RUNNER_ROOT/start_runners.sh" <<'STARTEOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$HOME/gs-runners"
for name in groundtalk ground_studio_mobile; do
  if pgrep -f "$ROOT/$name/bin/Runner.Listener" >/dev/null 2>&1; then
    echo "[OK] $name runner already running"
  else
    nohup "$ROOT/$name/run.sh" > "$ROOT/$name/runner.log" 2>&1 < /dev/null &
    echo "[STARTED] $name runner (log: $ROOT/$name/runner.log)"
  fi
done
STARTEOF
chmod +x "$RUNNER_ROOT/start_runners.sh"
bash "$RUNNER_ROOT/start_runners.sh"

echo ""
echo "============================================================"
echo " ALL DONE! Both private PC runners are now ONLINE (\$0/month)"
echo " - GroundTalk runner:          $RUNNER_ROOT/groundtalk"
echo " - GroundStudioMobile runner:  $RUNNER_ROOT/ground_studio_mobile"
echo " After PC reboot, run:         bash ~/gs-runners/start_runners.sh"
echo "============================================================"
