cask "silly-tray" do
  version "1.1.0"
  sha256 "3e79bf78c927217709e2f9f9180e6dff45aba289e0b89a34f9ab6c488e610afe"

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
