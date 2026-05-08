import os
from datetime import datetime


def export_pdf(entries: list, output_path: str, title: str = "Time Entries Report") -> str:
    try:
        from reportlab.lib.pagesizes import A4, landscape
        from reportlab.lib import colors
        from reportlab.platypus import SimpleDocTemplate, Table, TableStyle, Paragraph, Spacer
        from reportlab.lib.styles import getSampleStyleSheet
    except ImportError:
        raise RuntimeError("reportlab not installed. Run: pip install reportlab")

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    doc = SimpleDocTemplate(output_path, pagesize=landscape(A4))
    styles = getSampleStyleSheet()
    elements = []

    elements.append(Paragraph(title, styles['Title']))
    elements.append(Paragraph(
        f"Generated: {datetime.now().strftime('%Y-%m-%d %H:%M')}",
        styles['Normal']
    ))
    elements.append(Spacer(1, 12))

    if not entries:
        elements.append(Paragraph("No data for the selected period.", styles['Normal']))
        doc.build(elements)
        return output_path

    display_keys = ['task_name', 'category', 'start_time', 'end_time', 'duration_ms', 'notes']
    headers = [k.replace('_', ' ').title() for k in display_keys]

    table_data = [headers]
    for entry in entries:
        row = []
        for key in display_keys:
            v = entry.get(key, '')
            if key in ('start_time', 'end_time') and v:
                v = datetime.fromtimestamp(v / 1000).strftime('%Y-%m-%d %H:%M')
            elif key == 'duration_ms' and v:
                total_sec = v // 1000
                h, rem = divmod(total_sec, 3600)
                m, s = divmod(rem, 60)
                v = f"{h:02d}:{m:02d}:{s:02d}"
            row.append(str(v or ''))
        table_data.append(row)

    table = Table(table_data, repeatRows=1)
    table.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, 0), colors.HexColor('#6366F1')),
        ('TEXTCOLOR', (0, 0), (-1, 0), colors.white),
        ('FONTNAME', (0, 0), (-1, 0), 'Helvetica-Bold'),
        ('FONTSIZE', (0, 0), (-1, 0), 9),
        ('ROWBACKGROUNDS', (0, 1), (-1, -1), [colors.white, colors.HexColor('#F5F5F5')]),
        ('FONTSIZE', (0, 1), (-1, -1), 8),
        ('GRID', (0, 0), (-1, -1), 0.5, colors.HexColor('#E0E0E0')),
        ('PADDING', (0, 0), (-1, -1), 4),
    ]))
    elements.append(table)
    doc.build(elements)
    return output_path
