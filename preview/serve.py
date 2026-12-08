"""Local interactive preview of the Salat iPhone flow."""
import ctypes as c
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
import tempfile
from urllib.parse import parse_qs, urlsplit
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parent
ASSETS = ROOT.parent / "ios/Salat/Assets.xcassets"
LANDMARKS = ASSETS / "TowerLandmarks.dataset/landmarks.json"
PHOTOS = {f"/landmarks/{landmark['id']}.jpg": ASSETS / f"{landmark['id']}.imageset/photo.jpg"
          for landmark in json.loads(LANDMARKS.read_text())}
CITIES = {
    "Amsterdam": ("Netherlands", 52.3676, 4.9041, "Europe/Amsterdam"),
    "London": ("United Kingdom", 51.5072, -0.1276, "Europe/London"),
    "Mecca": ("Saudi Arabia", 21.4225, 39.8262, "Asia/Riyadh"),
    "New York": ("United States", 40.7128, -74.0060, "America/New_York"),
}

class Settings(c.Structure):
    _fields_ = [
        ("latitude", c.c_double), ("longitude", c.c_double),
        ("method", c.c_int32), ("asr", c.c_int32), ("high_latitude", c.c_int32),
        ("isha_end", c.c_int32), ("utc_offset_minutes", c.c_int32),
    ]


def schedule(query):
    _, lat, lon, tz = CITIES[query["city"][0]]
    options = [int(query.get(key, ["0"])[0]) for key in ("method", "asr", "latitudeRule", "isha")]
    if any(not 0 <= value < size for value, size in zip(options, (6, 2, 4, 3))):
        raise ValueError("Invalid calculation option")
    zone = ZoneInfo(tz)
    now = datetime.now(zone)
    day = (now.date() - datetime(1970, 1, 1).date()).days
    settings = Settings(lat, lon, *options, int(now.utcoffset().total_seconds() // 60))

    def windows(date):
        output = (c.c_int64 * 10)()
        CORE.salat_windows(date, c.byref(settings), output)
        return [[None if value == -(2**63) else value for value in output[i:i + 2]]
                for i in range(0, 10, 2)]

    return {"timezone": tz, "today": windows(day), "tomorrow": windows(day + 1)}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        target = urlsplit(self.path)
        if target.path == "/api/schedule":
            try:
                body = schedule(parse_qs(target.query))
            except (KeyError, ValueError):
                self.send_error(400)
                return
            self.send_body(json.dumps(body).encode(), "application/json")
        elif target.path == "/api/cities":
            self.send_body(json.dumps({city: item[0] for city, item in CITIES.items()}).encode(), "application/json")
        elif target.path == "/api/landmarks":
            self.send_body(LANDMARKS.read_bytes(), "application/json")
        elif target.path in PHOTOS:
            self.send_body(PHOTOS[target.path].read_bytes(), "image/jpeg")
        elif target.path in ("/", "/index.html"):
            self.send_body((ROOT / "index.html").read_bytes(), "text/html")
        else:
            self.send_error(404)

    def send_body(self, body, content_type):
        self.send_response(200)
        self.send_header("Content-Type", content_type if content_type.startswith("image/") else content_type + "; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temp:
        library = Path(temp) / "libsalat.so"
        subprocess.run(["odin", "build", str(ROOT.parent / "core"), "-build-mode:shared",
                        "-no-entry-point", f"-out:{library}"], check=True)
        CORE = c.CDLL(str(library))
        CORE.salat_windows.argtypes = [c.c_int32, c.POINTER(Settings), c.POINTER(c.c_int64)]
        CORE.salat_windows.restype = None
        with ThreadingHTTPServer(("127.0.0.1", 8765), Handler) as server:
            print("Salat preview at http://127.0.0.1:8765", flush=True)
            server.serve_forever()
