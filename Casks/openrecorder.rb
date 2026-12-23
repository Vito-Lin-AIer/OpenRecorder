# Private release assets need GitHub CLI authentication, including on fresh installs.
class OpenRecorderDownloadStrategy < CurlDownloadStrategy
  def resolve_url_basename_time_file_size(url, timeout: nil)
    [url, File.basename(url), nil, nil, nil, false]
  end

  def _fetch(url:, resolved_url:, timeout:)
    gh = HOMEBREW_PREFIX/"bin/gh"
    raise "Install GitHub CLI with brew install gh, then run gh auth login" unless gh.executable?

    temporary_path.dirname.mkpath
    args = ["release", "download", "v#{version}", "--repo", "github.com/Vito-Lin-AIer/OpenRecorder",
            "--pattern", File.basename(url), "--output", temporary_path, "--clobber"]
    command!(gh, args: args, timeout: timeout)
  end
end

cask "openrecorder" do
  arch arm: "arm64", intel: "x86_64"

  version "1.0.0"
  sha256 arm:   "939a0a1816de4b93321bf28af51feea6b037beb5dc73a1e4933a095334fbe893",
         intel: "916e196c0c36ea207964f32b4d4facc154c10fa5b74eec3a3dd3c3f669365edd"

  url "https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v#{version}/OpenRecorder-#{version}-macOS-#{arch}.dmg",
      using: OpenRecorderDownloadStrategy
  name "OpenRecorder"
  desc "Screen recorder with acoustic echo cancellation and camera overlays"
  homepage "https://github.com/Vito-Lin-AIer/OpenRecorder"

  depends_on macos: :ventura

  app "OpenRecorder.app"
end
