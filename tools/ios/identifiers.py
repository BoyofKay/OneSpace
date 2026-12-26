"""The names that Apple knows OneSpace by. Every iOS build script reads them here.

The live App Group and Share Extension have new names because the old ones
(group.com.onespace.onespace and com.onespace.onespace.ShareExtension) stayed
with the previous publisher's Apple account. The app's own ID never changes.
"""
BUNDLES = {"qa": "com.onespace.onespace.qa", "production": "com.onespace.onespace"}
SHARE_EXTENSIONS = {"qa": "com.onespace.onespace.qa.ShareExtension",
                    "production": "com.onespace.onespace.Share"}
SHARE_GROUPS = {"qa": "group.com.onespace.onespace.qa",
                "production": "group.com.onespace.onespace.shared"}
