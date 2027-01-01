"""Runs the script end to end against fake Tally and NVIDIA servers.

  python -m unittest test_tally_ai_insert
"""
import copy
import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest
import xml.etree.ElementTree as ET
from http.server import BaseHTTPRequestHandler, HTTPServer

LEDGERS = (b'<ENVELOPE><LEDGER NAME="Cash"><PARENT>&#4; Cash-in-Hand</PARENT></LEDGER>'
           b'<LEDGER NAME="Rent &amp; Rates"/></ENVELOPE>')
CREATED = b"<RESPONSE><CREATED>1</CREATED><ERRORS>0</ERRORS></RESPONSE>"
DRAFT = {
    "voucher_type": "Payment", "date": "2026-04-02", "party_ledger": "",
    "reference": "", "narration": "Rent <April>",
    "entries": [{"ledger": "rent & rates", "side": "debit", "amount": "5,000"},
                {"ledger": "Cash", "side": "credit", "amount": 5000}],
}


class Fake(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        s = self.server
        if self.path == "/ai":
            s.ai_requests.append(json.loads(body))
            out = json.dumps({"choices": [{"finish_reason": "stop", "message": {
                "content": "```json\n" + json.dumps(s.draft) + "\n```"}}]}).encode()
        elif b"Import Data" in body:
            s.imports.append(body)
            out = s.import_reply
        else:
            out = LEDGERS
        self.send_response(200)
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def log_message(self, *args):
        pass


class EndToEnd(unittest.TestCase):
    def setUp(self):
        self.s = HTTPServer(("127.0.0.1", 0), Fake)
        self.s.draft, self.s.import_reply = copy.deepcopy(DRAFT), CREATED
        self.s.ai_requests, self.s.imports = [], []
        threading.Thread(target=self.s.serve_forever, daemon=True).start()
        self.addCleanup(self.s.server_close)
        self.addCleanup(self.s.shutdown)

    def run_cli(self, *args, answer="y\n"):
        url = f"http://127.0.0.1:{self.s.server_port}"
        env = dict(os.environ, TALLY_URL=url, NVIDIA_API_URL=url + "/ai",
                   NVIDIA_API_KEY="test", NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
        return subprocess.run(
            [sys.executable, "tally_ai_insert.py", "--company", "A & B", "rent", *args],
            input=answer, capture_output=True, text=True, env=env,
            cwd=os.path.dirname(os.path.abspath(__file__)))

    def test_insert(self):
        r = self.run_cli()
        self.assertEqual(r.returncode, 0, r.stderr)
        root = ET.fromstring(self.s.imports[0])
        self.assertEqual(root.findtext(".//SVCURRENTCOMPANY"), "A & B")
        self.assertEqual(root.findtext(".//NARRATION"), "Rent <April>")
        rows = [(e.findtext("LEDGERNAME"), e.findtext("ISDEEMEDPOSITIVE"),
                 e.findtext("AMOUNT")) for e in root.iter("ALLLEDGERENTRIES.LIST")]
        self.assertEqual(rows, [("Rent & Rates", "Yes", "-5000.00"),
                                ("Cash", "No", "5000.00")])

    def test_declined_and_dry_run_insert_nothing(self):
        self.assertIn("Cancelled", self.run_cli(answer="\n").stdout)
        self.assertIn("Dry run", self.run_cli("--dry-run").stdout)
        self.assertEqual(self.s.imports, [])

    def test_bad_drafts_are_rejected(self):
        changes = {
            "do not equal": lambda d: d["entries"][1].update(amount=4000),
            "does not exist": lambda d: d["entries"][0].update(ledger="Made Up"),
            "Invalid amount": lambda d: d["entries"][0].update(amount="NaN"),
            "Invalid date": lambda d: d.update(date="2026-02-30"),
            "more information": lambda d: d.update(error="amount missing"),
        }
        for message, change in changes.items():
            with self.subTest(message):
                self.s.draft = copy.deepcopy(DRAFT)
                change(self.s.draft)
                r = self.run_cli()
                self.assertEqual(r.returncode, 1)
                self.assertIn(message, r.stderr)
        self.assertEqual(self.s.imports, [])

    def test_line_error_is_failure(self):
        self.s.import_reply = (b"<RESPONSE><LINEERROR>Date out of range</LINEERROR>"
                               b"<CREATED>0</CREATED><ERRORS>0</ERRORS></RESPONSE>")
        r = self.run_cli()
        self.assertEqual(r.returncode, 1)
        self.assertIn("Date out of range", r.stderr)

    def test_image_is_sent(self):
        with tempfile.NamedTemporaryFile(suffix=".png") as f:
            f.write(b"png")
            f.flush()
            self.run_cli("--dry-run", "--image", f.name)
        part = self.s.ai_requests[0]["messages"][1]["content"][1]
        self.assertEqual(part["image_url"]["url"], "data:image/png;base64,cG5n")


if __name__ == "__main__":
    unittest.main()
