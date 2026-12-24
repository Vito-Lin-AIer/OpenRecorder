cask "openrecorder" do
  arch arm: "arm64", intel: "x86_64"

  version "1.0.1"
  sha256 arm:   "127a045fd7a2e88c225cd26baf834e4c6188dfb07435f84e91c4fd4fbab0eea0",
         intel: "9a297611d2e25f3a94580c6d763d80000000a168b0f5b191db8b319d598673ce"

  url "https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v#{version}/OpenRecorder-#{version}-macOS-#{arch}.dmg"
  name "OpenRecorder"
  desc "Screen recorder with acoustic echo cancellation and camera overlays"
  homepage "https://github.com/Vito-Lin-AIer/OpenRecorder"

  depends_on macos: :ventura

  app "OpenRecorder.app"
end
