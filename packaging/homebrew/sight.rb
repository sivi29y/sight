cask "sight" do
  version "0.1.0"
  sha256 "10be8213cdf92eab6c3642000b61a47f7b03c05ed1be8c0dcd7afc688c4bdd48"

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
