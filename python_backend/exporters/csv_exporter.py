import csv
import os
from datetime import datetime


def export_csv(entries: list, output_path: str) -> str:
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    with open(output_path, 'w', newline='', encoding='utf-8') as f:
        if not entries:
            f.write('')
            return output_path
        writer = csv.DictWriter(f, fieldnames=entries[0].keys())
        writer.writeheader()
        for entry in entries:
            row = {}
            for k, v in entry.items():
                if k in ('start_time', 'end_time', 'created_at', 'updated_at') and v:
                    row[k] = datetime.fromtimestamp(v / 1000).strftime('%Y-%m-%d %H:%M:%S')
                elif k == 'duration_ms' and v:
                    total_sec = v // 1000
                    h, rem = divmod(total_sec, 3600)
                    m, s = divmod(rem, 60)
                    row[k] = f"{h:02d}:{m:02d}:{s:02d}"
                else:
                    row[k] = v
            writer.writerow(row)
    return output_path
