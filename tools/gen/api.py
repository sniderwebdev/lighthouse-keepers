"""Tiny client for the two asset services. Keys are read from the author's
key file at call time and handed to curl on stdin, so they never appear in a
command line, a log or the repo."""
import subprocess, json, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from keys import keys

def _curl(method, url, header, body=None):
    cfg = 'header = "%s"\nheader = "Content-Type: application/json"\nuser-agent = "asset-client/1.0"\n' % header
    args = ['curl', '-sS', '-K', '-', '-X', method, url, '-w', '\n%{http_code}', '--max-time', '120']
    if body is not None:
        import tempfile; path = os.path.join(tempfile.gettempdir(), 'lk_gen_body.json')
        open(path, 'w').write(json.dumps(body))
        args += ['--data-binary', '@' + path]
    out = subprocess.run(args, input=cfg, capture_output=True, text=True).stdout
    text, _, code = out.rpartition('\n')
    try: data = json.loads(text)
    except Exception: data = {'raw': text[:400]}
    return int(code or 0), data

def meshy(method, path, body=None):
    return _curl(method, 'https://api.meshy.ai' + path, 'Authorization: Bearer ' + keys()['meshy_api_key'], body)

def flux(method, url, body=None):
    if url.startswith('/'): url = 'https://api.bfl.ai' + url
    return _curl(method, url, 'x-key: ' + keys()['flux_api_key'], body)

def download(url, dest):
    subprocess.run(['curl', '-sS', '-L', '-A', 'asset-client/1.0', '-o', dest, url], check=True)
