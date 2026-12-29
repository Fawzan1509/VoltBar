cask "voltbar" do
  version "1.6.0"
  sha256 "dbd136fb79944941dbd095add0a31ba76dbaf8fdbd625b67c17fd04a54b3f3bd"

  url "https://github.com/Fawzan1509/VoltBar/releases/download/v#{version}/VoltBar-v#{version}-arm64.dmg"
  name "VoltBar"
  desc "Native macOS menu bar battery, power, and peripheral monitor"
  homepage "https://github.com/Fawzan1509/VoltBar"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "VoltBar.app"
  binary "#{appdir}/VoltBar.app/Contents/MacOS/voltbar-cli", target: "voltbar"

  caveats <<~EOS
    VoltBar is ad-hoc signed. On first launch, right-click VoltBar.app and choose Open,
    or run:
      xattr -cr #{appdir}/VoltBar.app
  EOS

  zap trash: [
    "~/Library/Application Support/VoltBar",
    "~/Library/Preferences/local.voltbar.app.plist",
  ]
end
