from ..db.connection import get_db
from .time_entry_handler import get_time_entries
from ..exporters.csv_exporter import export_csv
from ..exporters.excel_exporter import export_excel
from ..exporters.pdf_exporter import export_pdf


def export_data(data: dict) -> dict:
    fmt = data.get('format', 'csv').lower()
    output_path = data['output_path']
    entries = get_time_entries(data)

    if fmt == 'csv':
        path = export_csv(entries, output_path)
    elif fmt == 'excel':
        path = export_excel(entries, output_path)
    elif fmt == 'pdf':
        path = export_pdf(entries, output_path)
    else:
        raise ValueError(f"Unknown export format: {fmt}")

    return {'file_path': path, 'count': len(entries)}
