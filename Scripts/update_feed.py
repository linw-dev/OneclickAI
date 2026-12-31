"""Configure or audit the Sparkle settings in a distribution bundle."""
from base64 import b64decode
from pathlib import Path
import argparse
import plistlib

ROOT = Path(__file__).resolve().parents[1]
IDENTIFIER = "com.oneclickai.menubar"
FEED = "https://linw-dev.github.io/OneclickAI/appcast.xml"


def configuration():
    key = (ROOT / "Scripts/Updates.pub").read_text().strip()
    if len(b64decode(key, validate=True)) != 32:
        raise SystemExit("Expected the 32-byte public update key")
    # Leave SUEnableAutomaticChecks unset. Sparkle asks for consent on
    # second launch. No user profile, automatic downloads or silent installs.
    return dict(SUFeedURL=FEED, SUPublicEDKey=key,
                SURequireSignedFeed=True, SURequireFeedBundleIdentifier=True,
                SUVerifyUpdateBeforeExtraction=True, SUSignedFeedFailureExpirationInterval=0,
                SUAllowsPackageUpdates=False, SUAllowsKeyRotationBeforeExtraction=False,
                SUEnableSystemProfiling=False, SUEnableJavaScript=False,
                SUAllowsAutomaticUpdates=False, SUAutomaticallyUpdate=False,
                SUScheduledCheckInterval=86400)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("configure", "validate"))
    parser.add_argument("plist", type=Path)
    args = parser.parse_args()
    info = plistlib.loads(args.plist.read_bytes())
    if info.get("CFBundleIdentifier") != IDENTIFIER:
        raise SystemExit("Only the distribution app may subscribe to the project feed")
    if args.action == "configure":
        info.update(configuration())
        args.plist.write_bytes(plistlib.dumps(info))
    options = {k: v for k, v in info.items() if k.startswith("SU")}
    if plistlib.dumps(options) != plistlib.dumps(configuration()):
        raise SystemExit("Unexpected Sparkle settings, public key or feed")
    print("Verified update settings for", IDENTIFIER, FEED)


if __name__ == "__main__":
    main()
