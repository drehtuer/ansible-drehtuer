"""A deliberate finding, removed again in the next commit."""

import subprocess
import sys

subprocess.run(sys.argv[1], shell=True, check=True)
