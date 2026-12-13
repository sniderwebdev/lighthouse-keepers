"""Where the service keys come from: the author's own file, read at call time.
Never copy a key into the repo, a log or a command line."""
import os, re, subprocess

KEYS_FILE = os.environ.get("LK_KEYS_FILE", os.path.expanduser("~/Desktop/AI-api-keys.rtf"))

def keys():
    text = subprocess.run(["textutil", "-convert", "txt", "-stdout", KEYS_FILE], capture_output=True, text=True).stdout
    return dict(re.findall(r"(\w+_api_key)\s*=\s*(\S+)", text))
