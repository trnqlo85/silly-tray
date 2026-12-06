cask "silly-tray" do
  version "1.2.0"
  sha256 "04824724a6ba28bf6fe070ac0dff2800834ed264bb8d99c97b0abbc8fdc2f34e"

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
