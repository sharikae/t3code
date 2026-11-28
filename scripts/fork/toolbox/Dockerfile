# mc の runner（Linux の使い捨てコンテナ。sudo なし・docker あり）の箱に無い道具をまとめた道具箱。
# - デスクトップ: libsecret のヘッダと pkg-config（ブラウザのシークレットの補助）・Rust（native/*）・ImageMagick・Xvfb
# - Android: JDK 17・Android の command-line tools（platform・build-tools・NDK・CMake は AGP がビルドのたびに
#   react-native の libs.versions.toml の版を取りに行くので入れない。上流が版を上げても直さなくてよい）
# - Node と pnpm: package.json の engines.node・packageManager と同じ版（toolbox.sh が build-arg で渡す）
# 使い方は scripts/fork/toolbox.sh と scripts/fork/android.sh。
FROM eclipse-temurin:17-jdk-noble

ARG NODE_VERSION=26.13.1
ARG PNPM_VERSION=12.14.0
# https://developer.android.com/studio#command-line-tools-only
ARG CMDLINE_TOOLS_BUILD=13114758

ENV ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    GRADLE_USER_HOME=/opt/gradle-home \
    RUSTUP_HOME=/opt/rust/rustup \
    CARGO_HOME=/opt/rust/cargo
ENV PATH=/opt/rust/cargo/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:/opt/android-sdk/emulator:$PATH

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates curl unzip xz-utils git python3 make g++ ccache file \
    pkg-config libsecret-1-dev imagemagick xvfb xauth \
    libgtk-3-0t64 libnss3 libgbm1 libasound2t64 libxss1 libxkbfile1 libdbus-1-3 \
    libpulse0 libxcomposite1 libxcursor1 libxi6 libxtst6 libxdamage1 libxrandr2 libgl1 libegl1 libbz2-1.0 \
  && rm -rf /var/lib/apt/lists/*

# Node は公式の配布物を SHASUMS256 で照合して入れる
RUN curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" \
  && curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" \
    | grep " node-v${NODE_VERSION}-linux-x64.tar.xz\$" | sha256sum -c - \
  && tar -xJf "node-v${NODE_VERSION}-linux-x64.tar.xz" -C /usr/local --strip-components=1 \
  && rm "node-v${NODE_VERSION}-linux-x64.tar.xz" \
  && npm install -g "pnpm@${PNPM_VERSION}" > /dev/null \
  && pnpm --version

# native/* は edition 2024（Rust 1.85 以上）。Ubuntu の rustc は古いので rustup の stable を入れる（上流の CI と同じ）
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path \
  && rustc --version

RUN mkdir -p "$ANDROID_HOME/cmdline-tools" "$GRADLE_USER_HOME" \
  && curl -fsSL "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_BUILD}_latest.zip" -o /tmp/clt.zip \
  && unzip -q /tmp/clt.zip -d /tmp/clt \
  && mv /tmp/clt/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" \
  && rm -rf /tmp/clt /tmp/clt.zip \
  && yes | sdkmanager --licenses > /dev/null \
  && sdkmanager --install platform-tools > /dev/null \
  && chown -R 1000:1000 "$ANDROID_HOME" "$GRADLE_USER_HOME" /opt/rust

# 作業ツリーを bind して書くので、runner と同じ uid 1000（イメージの ubuntu）で動かす
USER 1000
WORKDIR /home/ubuntu
