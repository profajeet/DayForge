import os
from datetime import datetime


def export_excel(entries: list, output_path: str) -> str:
    try:
        import openpyxl
        from openpyxl.styles import Font, PatternFill, Alignment
    except ImportError:
        raise RuntimeError("openpyxl not installed. Run: pip install openpyxl")

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = "Time Entries"

    if not entries:
        wb.save(output_path)
        return output_path

    header_fill = PatternFill("solid", fgColor="6366F1")
    header_font = Font(bold=True, color="FFFFFF")

    headers = list(entries[0].keys())
    for col, h in enumerate(headers, start=1):
        cell = ws.cell(row=1, column=col, value=h.replace('_', ' ').title())
        cell.font = header_font
        cell.fill = header_fill
        cell.alignment = Alignment(horizontal='center')

    for row_idx, entry in enumerate(entries, start=2):
        for col_idx, key in enumerate(headers, start=1):
            v = entry[key]
            if key in ('start_time', 'end_time', 'created_at', 'updated_at') and v:
                v = datetime.fromtimestamp(v / 1000).strftime('%Y-%m-%d %H:%M:%S')
            elif key == 'duration_ms' and v:
                total_sec = v // 1000
                h_val, rem = divmod(total_sec, 3600)
                m, s = divmod(rem, 60)
                v = f"{h_val:02d}:{m:02d}:{s:02d}"
            ws.cell(row=row_idx, column=col_idx, value=v)

    for col in ws.columns:
        max_len = max(len(str(c.value or '')) for c in col)
        ws.column_dimensions[col[0].column_letter].width = min(max_len + 2, 40)

    wb.save(output_path)
    return output_path
