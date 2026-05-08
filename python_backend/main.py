#!/usr/bin/env python3
"""
MyTracker Python backend.
Reads one JSON line from stdin, executes the command, writes one JSON line to stdout, exits.
"""
import sys
import json
import traceback


def main():
    raw = sys.stdin.readline().strip()
    if not raw:
        _error(None, 'EMPTY_INPUT', 'No input received')
        sys.exit(1)

    try:
        request = json.loads(raw)
    except json.JSONDecodeError as e:
        _error(None, 'INVALID_JSON', str(e))
        sys.exit(1)

    request_id = request.get('request_id', '')
    command = request.get('command', '')
    data = request.get('data', {})

    # Import here to avoid slow startup for invalid JSON
    from .router import route_command

    try:
        result = route_command(command, data)
        print(json.dumps({'status': 'ok', 'request_id': request_id, 'data': result}),
              flush=True)
    except Exception as e:
        _error(request_id, 'HANDLER_ERROR', str(e), traceback.format_exc())
        sys.exit(2)


def _error(request_id, code, message, trace=None):
    payload = {
        'status': 'error',
        'request_id': request_id,
        'error': {'code': code, 'message': message},
    }
    if trace:
        payload['error']['trace'] = trace
    print(json.dumps(payload), flush=True)


if __name__ == '__main__':
    main()
