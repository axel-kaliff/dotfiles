#!/usr/bin/env python3
"""Remind marked orchestrators when regular document cleanup is due.

© 2026 sics.ai
"""

import json
import stat
import sys
import time
from contextlib import suppress
from pathlib import Path

R_ROOT = Path('/space/personal/akaliff/hyperstar-3d-2026-09-29')


def main() -> None:
    with suppress(BaseException):
        event = json.load(sys.stdin)
        if 'agent_id' in event:
            return
        with (R_ROOT / 'ORCHESTRATOR_SESSION').open() as identity:
            session_id = identity.readline().strip()
        if session_id != event['session_id']:
            return
        entries = (path.lstat() for path in (R_ROOT / 'archive').iterdir())
        newest = max(
            max(info.st_mtime, info.st_ctime)
            for info in entries if stat.S_ISREG(info.st_mode)
        )
        age = time.time() - newest
        if age < 4 * 3600:
            return
        hours, minutes = divmod(int(age // 60), 60)
        archived_at = time.strftime('%H:%M', time.localtime(newest))
        text = (
            f'Doc cleanup due: the newest archive copy is from {archived_at} '
            f'({hours} h {minutes} min ago). Every 4 h (user, 2026-10-16) the '
            'orchestrator launches a cleanup worker with R/orch_jobs/DOC_CLEANUP_BRIEF.md '
            'as the template (refresh its doc list and current-state facts first). '
            'Launch it now; the reminder stops once the worker writes its first archive copy.'
        )
        print(json.dumps({'hookSpecificOutput': {
            'hookEventName': 'PostToolUse',
            'additionalContext': text,
        }}))


if __name__ == '__main__':
    main()
