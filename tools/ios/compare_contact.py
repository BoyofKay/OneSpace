"""One-time, not for main: the saved reviewer contact, encrypted so that only the
person checking it can read it. No test login and no notes."""
import base64, json, os, subprocess
from pathlib import Path
from apple_account import APP, fetch, token
from signing import private_key
b = token(private_key(os.environ["ASC_KEY_P8"]), os.environ["ASC_KEY_ID"].strip(), os.environ["ASC_ISSUER_ID"].strip())
app = fetch("apps", b, **{"filter[bundleId]": APP})[0]["data"][0]["id"]
v = next(x for x in fetch(f"apps/{app}/appStoreVersions", b)[0]["data"] if x["attributes"]["versionString"] == "1.1.0")
a = fetch(f"appStoreVersions/{v['id']}/appStoreReviewDetail", b)[0]["data"]["attributes"]
text = json.dumps([a[k] for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")]).encode()
out = subprocess.run(["openssl", "pkeyutl", "-encrypt", "-pubin", "-inkey", str(Path(__file__).with_name("compare_pub.pem")),
                      "-pkeyopt", "rsa_padding_mode:oaep"], input=text, capture_output=True, check=True).stdout
print("SEALED", base64.b64encode(out).decode())
