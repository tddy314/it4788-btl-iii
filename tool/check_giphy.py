import json
import os
import sys
from urllib.parse import urlencode, urlsplit
from urllib.request import urlopen

def check(key):
    if not key or key != key.strip():
        sys.exit("Set the platform GIPHY API key in Actions secrets.")
    query = urlencode(dict(api_key=key, q="cat", rating="g", limit=5))
    try:
        with urlopen("https://api.giphy.com/v1/gifs/search?" + query, timeout=15) as response:
            data = json.load(response)["data"]
        for item in data:
            url = urlsplit(item["images"]["fixed_width"]["url"])
            if url.scheme == "https" and (url.hostname or "").endswith(".giphy.com") and url.path.endswith(".gif"):
                return
    except Exception:
        # Never print the request URL because it includes the key.
        sys.exit("GIPHY Search failed. Check platform key, quota and connectivity.")
    sys.exit("GIPHY Search did not return usable GIFs.")

if __name__ == "__main__":
    check(os.getenv("GIPHY_API_KEY"))
