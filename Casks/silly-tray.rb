cask "silly-tray" do
  version "1.0.0"
  sha256 "dc8633fd80831b59f2b3d5dd07e9d4fb1b81c10f1e09cbb21c2fd9063187f419"

  url "https://github.com/trnqlo85/silly-tray/releases/download/v#{version}/SillyTray-#{version}.dmg"
  name "Silly Tray"
  desc "Tiny macOS menu bar tray for your newest Downloads and Desktop files"
  homepage "https://github.com/trnqlo85/silly-tray"

  depends_on macos: ">= :ventura"

  app "Silly Tray.app"

  zap trash: [
    "~/Library/Preferences/com.trnqlo85.SillyTray.plist",
  ]
end
