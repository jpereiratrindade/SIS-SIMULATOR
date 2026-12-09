#!/usr/bin/env python3
"""Safe passive probe CLI for DJI RC 2 physical buttons and switches."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from gui.rc2_probe import main

if __name__ == "__main__":
    main()
