import json
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def _respond(self, status: int, body: dict) -> None:
        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self) -> None:
        if self.path == "/":
            self._respond(
                200,
                {
                    "app": os.getenv("APP_NAME", "demo-service"),
                    "version": os.getenv("VERSION", "0.1.0"),
                    "pod": os.getenv("HOSTNAME", socket.gethostname()),
                },
            )
        elif self.path == "/healthz":
            self._respond(200, {"status": "ok"})
        else:
            self._respond(404, {"error": "not found"})

    def log_message(self, format: str, *args) -> None:
        if args and "/healthz" in str(args[0]):
            return
        super().log_message(format, *args)


if __name__ == "__main__":
    port = int(os.getenv("PORT", "8080"))
    server = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    print(f"Serving on 0.0.0.0:{port}", flush=True)
    server.serve_forever()
