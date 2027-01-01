# working-tally-claude-license

- `tally_ledger_report.py` - export a ledger statement from TallyPrime to CSV.
- `tally_ai_insert.py` - insert vouchers from plain language or a bill photo
  using NVIDIA Nemotron 3.5 Super. Needs `NVIDIA_API_KEY`; you confirm each
  voucher before it is saved.

  ```
  python tally_ai_insert.py --company "My Company" "Paid 5000 rent by cash today"
  ```

  Your text, the image and the company's ledger names are sent to NVIDIA.
