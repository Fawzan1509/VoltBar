cask "voltbar" do
  version "1.9.0"
  sha256 "1900a4e605150cdfef1c5388b16291a4864ec8d21341ef28adad4f2b488fe15e"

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
