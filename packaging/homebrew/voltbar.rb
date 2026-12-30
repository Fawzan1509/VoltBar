cask "voltbar" do
  version "2.4.0"
  sha256 "ae7a104a46b0a1d7ad0097c1d738304e363453d8f0961b3c73e5bfe2a38076dc"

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
