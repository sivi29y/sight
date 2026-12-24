cask "sight" do
  version "0.1.0"
  sha256 "e648e70882b73c5bcbe1302526c5791712078333b52cfc7b3496e116051bab88"

  url "https://github.com/sivi29y/sight/releases/download/v#{version}/Sight-#{version}-mac.dmg"
  name "Sight"
  desc "Reminds you to rest your eyes every 20 minutes of screen time"
  homepage "https://github.com/sivi29y/sight"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "Sight.app"

  uninstall quit: "com.tripletwenty.sight.mac"

  zap trash: "~/Library/Preferences/com.tripletwenty.sight.mac.plist"
end
