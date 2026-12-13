cask "mildly-interesting-notch" do
  version "0.2.0"
  sha256 "7f96958f579995a7859ffb40814b997b8b2b1a0a815720f1634dd12e1ca9531e"

  url "https://github.com/Anshrk/Mildly-Interesting-Notch/releases/download/v#{version}/MildlyInterestingNotch-#{version}.zip"
  name "Mildly Interesting Notch"
  desc "Notch utilities: notes, window snapping, volume mixer and more"
  homepage "https://github.com/Anshrk/Mildly-Interesting-Notch"

  depends_on macos: :sonoma

  app "Mildly Interesting Notch.app"

  # The app is signed with a free Apple Development certificate and is not notarized,
  # so macOS would block it on first launch. Clear the quarantine flag after install.
  postflight_steps do
    run "/usr/bin/xattr",
        args:           ["-dr", "com.apple.quarantine", "{{appdir}}/Mildly Interesting Notch.app"],
        writable_paths: ["{{appdir}}/Mildly Interesting Notch.app"]
  end

  zap trash: [
    "~/Library/Application Support/boringNotch",
    "~/Library/Containers/mildlyinteresting.notch",
    "~/Library/Containers/mildlyinteresting.notch.BoringNotchXPCHelper",
    "~/Library/Preferences/mildlyinteresting.notch.plist",
  ]
end
