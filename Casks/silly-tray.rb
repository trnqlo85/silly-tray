cask "silly-tray" do
  version "1.1.0"
  sha256 "a470fdd79c16d032b6f7754f8dd26ced379828b024407cbf2ef96d14c1b9a72a"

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
