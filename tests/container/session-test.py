"""Two loopback origins stand in for a portal and its identity provider."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from queue import Queue
import subprocess
import threading

events = Queue()


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/signin":
            self.send_response(302)
            self.send_header("Set-Cookie", "fixture=ready; HttpOnly; SameSite=Lax; Path=/")
            self.send_header("Location", app + "/ready")
        elif self.path == "/app":
            self.send_response(302)
            self.send_header("Location", provider + "/authorize")
        elif self.path == "/authorize":
            self.send_response(302)
            route = "/accepted" if self.headers.get("Cookie") == "fixture=ready" else "/signed-out"
            self.send_header("Set-Cookie", "fixture=; Max-Age=0; Path=/")
            self.send_header("Location", app + route)
        else:
            self.send_response(200)
            if self.path in ("/ready", "/accepted", "/signed-out"):
                events.put(self.path)
        self.end_headers()


server = ThreadingHTTPServer(("127.0.0.1", 0), Site)
provider = f"http://127.0.0.1:{server.server_port}"
app = f"http://localhost:{server.server_port}"
threading.Thread(target=server.serve_forever, daemon=True).start()
# Keep all real browser arguments and profile choices, replacing only the
# final destination. No institution or real account is involved.
browser = Path.home() / "fixture-browser"
browser.write_text(f"""#!/bin/bash
[[ ${{@: -2:1}} == --new-window ]] || exit 1
case "${{!#}}" in
https://school.example.edu/) target="{provider}/signin" ;;
https://classroom.google.com/) target="{app}/app" ;;
*) exit 2 ;;
esac
exec chromium "${{@:1:$#-1}}" "$target"
""")
browser.chmod(0o700)
config = Path.home() / ".config/omarchohard/config"
cli = "/src/bin/omarchohard"
for profile, command, expected in [
    ("isolated", ["login", "school"], "/ready"),
    ("isolated", ["launch", "classroom"], "/accepted"),
    ("isolated", ["launch", "classroom"], "/signed-out"),
    ("isolated", ["login", "school"], "/ready"),
    ("default", ["launch", "classroom"], "/signed-out"),
    ("isolated", ["open", "https://classroom.google.com/"], "/accepted"),
]:
    config.write_text(f"browser={browser}\nprofile={profile}\nportal_school=https://school.example.edu/\n")
    subprocess.run([cli, *command], check=True)
    result = events.get(timeout=25)
    if result != expected:
        raise RuntimeError(f"{profile} {command}: {result} instead of {expected}")
    print(profile, *command, result, flush=True)
