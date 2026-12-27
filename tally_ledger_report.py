#!/usr/bin/env python3
"""
Pull a Ledger statement (vouchers + running balance) out of TallyPrime
over its built-in HTTP/XML interface, and save it as a CSV.

SETUP (one-time, in TallyPrime):
  1. Open TallyPrime with the company you want to query.
  2. Go to Help (F1) > Settings > Connectivity.
     - Set "Client/Server configuration" (or "TallyPrime acts as") to
       "Both" or "Server".
     - Make sure the port is 9000 (the default). If you changed it,
       update PORT below.
  3. Leave TallyPrime open and the company loaded while you run this
     script - it talks to the running Tally instance, there is no
     separate service.

USAGE:
  pip install requests
  python tally_ledger_report.py

  Edit the CONFIG block below first: company name, ledger name, and
  the date range.

NOTES:
  - Tally's XML schema differs a bit between report types and
    versions, so this script also saves the raw XML it got back
    (tally_raw_response.xml) next to the CSV. If the CSV comes out
    empty or looks wrong, open that file and look for the ledger's
    voucher entries - paste a snippet back and the parser can be
    adjusted to match your exact Tally version's tag names.
"""

import csv
import sys
import xml.etree.ElementTree as ET

import requests

# ----------------------- CONFIG - edit these -----------------------

TALLY_URL = "http://localhost:9000"

COMPANY_NAME = "Your Company Name Exactly As In Tally"
LEDGER_NAME = "Customer Or Supplier Ledger Name Exactly As In Tally"

# YYYYMMDD
FROM_DATE = "20250401"
TO_DATE = "20260327"

OUTPUT_CSV = "ledger_statement.csv"
RAW_XML_DUMP = "tally_raw_response.xml"

# ---------------------------------------------------------------------

REQUEST_XML = f"""<ENVELOPE>
 <HEADER>
  <TALLYREQUEST>Export Data</TALLYREQUEST>
 </HEADER>
 <BODY>
  <EXPORTDATA>
   <REQUESTDESC>
    <REPORTNAME>Ledger Vouchers</REPORTNAME>
    <STATICVARIABLES>
     <SVCURRENTCOMPANY>{COMPANY_NAME}</SVCURRENTCOMPANY>
     <SVFROMDATE>{FROM_DATE}</SVFROMDATE>
     <SVTODATE>{TO_DATE}</SVTODATE>
     <LEDGERNAME>{LEDGER_NAME}</LEDGERNAME>
     <EXPLODEFLAG>Yes</EXPLODEFLAG>
    </STATICVARIABLES>
   </REQUESTDESC>
  </EXPORTDATA>
 </BODY>
</ENVELOPE>"""


def fetch_raw_xml() -> bytes:
    try:
        resp = requests.post(
            TALLY_URL,
            data=REQUEST_XML.encode("utf-8"),
            headers={"Content-Type": "text/xml"},
            timeout=30,
        )
    except requests.exceptions.ConnectionError:
        sys.exit(
            "Could not reach TallyPrime at "
            f"{TALLY_URL}. Is TallyPrime open with the company loaded, "
            "and is the HTTP server enabled under "
            "Help (F1) > Settings > Connectivity?"
        )
    resp.raise_for_status()
    return resp.content


def parse_vouchers(raw_xml: bytes):
    """
    Best-effort parse of the voucher rows out of the response.
    Tally's XML tag names vary by version/report, so this looks for
    any <VOUCHER> elements and pulls out the common fields. Anything
    it can't find is left blank rather than crashing, so you still get
    a CSV to eyeball.
    """
    try:
        root = ET.fromstring(raw_xml)
    except ET.ParseError as e:
        print(f"Could not parse XML response ({e}). "
              f"See {RAW_XML_DUMP} for the raw reply.")
        return []

    rows = []
    for voucher in root.iter("VOUCHER"):
        def text(tag, default=""):
            el = voucher.find(tag)
            return el.text.strip() if el is not None and el.text else default

        date = text("DATE")
        vch_type = text("VOUCHERTYPENAME")
        vch_no = text("VOUCHERNUMBER")
        narration = text("NARRATION")

        debit = ""
        credit = ""
        for entry in voucher.iter("ALLLEDGERENTRIES.LIST"):
            amount_el = entry.find("AMOUNT")
            is_deemed_positive = entry.find("ISDEEMEDPOSITIVE")
            if amount_el is None or amount_el.text is None:
                continue
            amount = amount_el.text.strip()
            if is_deemed_positive is not None and is_deemed_positive.text == "Yes":
                debit = amount.lstrip("-")
            else:
                credit = amount.lstrip("-")

        rows.append({
            "Date": date,
            "Voucher Type": vch_type,
            "Voucher No": vch_no,
            "Debit": debit,
            "Credit": credit,
            "Narration": narration,
        })
    return rows


def main():
    raw_xml = fetch_raw_xml()
    with open(RAW_XML_DUMP, "wb") as f:
        f.write(raw_xml)
    print(f"Saved raw response to {RAW_XML_DUMP}")

    rows = parse_vouchers(raw_xml)
    if not rows:
        print(
            "No voucher rows were parsed. Open "
            f"{RAW_XML_DUMP} to check the ledger name, company name and "
            "date range, or to see the actual tag names your Tally "
            "version used."
        )
        return

    with open(OUTPUT_CSV, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(
            f, fieldnames=["Date", "Voucher Type", "Voucher No", "Debit", "Credit", "Narration"]
        )
        writer.writeheader()
        writer.writerows(rows)

    print(f"Wrote {len(rows)} voucher rows to {OUTPUT_CSV}")


if __name__ == "__main__":
    main()
