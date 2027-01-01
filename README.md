# working-tally-claude-license

- `tally_ledger_report.py` - export a ledger statement from TallyPrime to CSV.
- `my_ai/` - your own AI chat page, powered by NVIDIA Nemotron 3.5 Super.
  Needs Python 3 and an API key from https://build.nvidia.com. On Windows:

  ```
  set NVIDIA_API_KEY=nvapi-...
  python my_ai/app.py
  ```

  Then open http://localhost:8000. Messages and photos are sent to NVIDIA.
