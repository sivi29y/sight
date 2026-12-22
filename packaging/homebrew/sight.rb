cask "sight" do
  version "0.1.0"
  sha256 "c2b36a7e1615e9d7654c6663b86a3042e1fabc80a81f34fa64b9a416e27695d5"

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
