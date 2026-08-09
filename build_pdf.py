"""Convert moderator_panel_audit.md to moderator_panel_audit.pdf using fpdf2.

Strategy:
- Strip Markdown to plain text (headings, paragraphs, list items, code blocks, tables).
- Render headings in larger / bold fonts, code in monospace, tables as grid.
- Page break when nearing bottom margin.
"""
import re
from fpdf import FPDF

MD_PATH = r"d:\ScholarBird-Scholarship-Finder-App-main\ScholarBird-Scholarship-Finder-App-main\moderator_panel_audit.md"
PDF_PATH = r"d:\ScholarBird-Scholarship-Finder-App-main\ScholarBird-Scholarship-Finder-App-main\moderator_panel_audit.pdf"

with open(MD_PATH, "r", encoding="utf-8") as f:
    md = f.read()

# Normalize common Unicode characters to latin-1-safe equivalents so fpdf2's
# core fonts can render them.
_REPLACEMENTS = {
    "\u2014": "--",   # em dash
    "\u2013": "-",    # en dash
    "\u2018": "'",    # left single quote
    "\u2019": "'",    # right single quote
    "\u201C": '"',    # left double quote
    "\u201D": '"',    # right double quote
    "\u2026": "...",  # ellipsis
    "\u00B7": "*",    # middle dot
    "\u2022": "*",    # bullet
    "\u2192": "->",   # right arrow
    "\u2190": "<-",   # left arrow
    "\u2264": "<=",   # less than or equal
    "\u2265": ">=",   # greater than or equal
    "\u00A0": " ",    # non-breaking space
    "\u00B1": "+/-",  # plus-minus
    "\u00D7": "x",    # multiplication
    "\u00F7": "/",    # division
    "\u2713": "[x]",  # check
    "\u2717": "[ ]",  # ballot x
    "\u2605": "*",    # star
    "\u2606": "*",    # star outline
    "\u25CF": "*",    # black circle
    "\u25CB": "o",    # circle
    "\u00B0": " deg", # degree
    "\u00A9": "(c)",  # copyright
    "\u00AE": "(R)",  # registered
    "\u2122": "(TM)", # trademark
}
for old, new in _REPLACEMENTS.items():
    md = md.replace(old, new)

# Drop any remaining non-latin-1 characters to avoid fpdf2 errors.
md = md.encode("latin-1", "replace").decode("latin-1")

lines = md.split("\n")

pdf = FPDF(format="A4")
pdf.set_auto_page_break(auto=False, margin=15)
pdf.set_margins(left=15, top=15, right=15)
pdf.add_page()

PAGE_W = pdf.w - pdf.l_margin - pdf.r_margin  # usable width


def set_font(size=10, style="", family="Helvetica"):
    pdf.set_font(family, style=style, size=size)


def ensure_space(h):
    if pdf.get_y() + h > pdf.h - pdf.b_margin:
        pdf.add_page()


def write_wrapped(text, size=10, style="", family="Helvetica"):
    set_font(size=size, style=style, family=family)
    text = text.encode("latin-1", "replace").decode("latin-1")
    pdf.multi_cell(PAGE_W, size * 1.35, text)


def render_table(rows):
    if not rows:
        return
    # Normalise row widths
    n = len(rows[0])
    col_w = PAGE_W / n
    row_h = 6
    # Header row
    ensure_space(row_h * 2)
    set_font(size=8, style="B")
    pdf.set_fill_color(230, 230, 230)
    y0 = pdf.get_y()
    x0 = pdf.l_margin
    for i, cell in enumerate(rows[0]):
        # strip any non-latin-1 just in case
        cell = cell.encode("latin-1", "replace").decode("latin-1")
        pdf.set_xy(x0 + i * col_w, y0)
        # Word-wrap inside cell manually (simple)
        pdf.multi_cell(col_w, row_h, str(cell), border=1, fill=True, max_line_height=row_h)
    # After multi_cell, y advances; reset for next row
    y_after_header = pdf.get_y()
    set_font(size=8)
    for r in rows[1:]:
        ensure_space(row_h * 2)
        y0 = pdf.get_y()
        x0 = pdf.l_margin
        for i, cell in enumerate(r):
            cell = cell.encode("latin-1", "replace").decode("latin-1")
            pdf.set_xy(x0 + i * col_w, y0)
            pdf.multi_cell(col_w, row_h, str(cell), border=1, max_line_height=row_h)
        # ensure consistent y for next row by snapping
        pdf.set_xy(pdf.l_margin, max(pdf.get_y(), y0 + row_h))


def parse_table(buffer):
    # buffer is a list of lines starting with "|"
    rows = []
    for ln in buffer:
        cells = [c.strip() for c in ln.strip().strip("|").split("|")]
        rows.append(cells)
    # Drop the separator row (---)
    rows = [r for r in rows if not all(re.match(r"^[-:\s]+$", c) for c in r)]
    return rows


def flush_paragraph(buffer):
    text = " ".join(buffer).strip()
    buffer.clear()
    if not text:
        return
    write_wrapped(text, size=10)


def flush_code(buffer):
    if not buffer:
        return
    text = "\n".join(buffer)
    buffer.clear()
    # Render as a single multi-line block in monospace
    for ln in text.split("\n"):
        ln = ln.encode("latin-1", "replace").decode("latin-1")
        ensure_space(6)
        set_font(size=8, family="Courier")
        pdf.multi_cell(PAGE_W, 4.5, ln)


para_buf = []
code_buf = []
table_buf = []
in_code = False

i = 0
while i < len(lines):
    ln = lines[i]

    # Code fence
    if ln.strip().startswith("```"):
        # Flush any pending paragraph
        flush_paragraph(para_buf)
        if not in_code:
            in_code = True
        else:
            flush_code(code_buf)
            in_code = False
        i += 1
        continue

    if in_code:
        code_buf.append(ln)
        i += 1
        continue

    # Horizontal rule
    if re.match(r"^\s*-{3,}\s*$", ln):
        flush_paragraph(para_buf)
        ensure_space(4)
        y = pdf.get_y()
        pdf.line(pdf.l_margin, y + 1, pdf.l_margin + PAGE_W, y + 1)
        pdf.set_y(y + 4)
        i += 1
        continue

    # Headings
    m = re.match(r"^(#{1,6})\s+(.*)$", ln)
    if m:
        flush_paragraph(para_buf)
        level = len(m.group(1))
        text = m.group(2).strip()
        sizes = {1: 18, 2: 14, 3: 12, 4: 11, 5: 11, 6: 10}
        size = sizes.get(level, 10)
        ensure_space(size * 2 + 4)
        if level == 1:
            pdf.ln(2)
        write_wrapped(text, size=size, style="B")
        if level <= 2:
            pdf.ln(1)
        i += 1
        continue

    # Table row
    if ln.strip().startswith("|") and ln.strip().endswith("|"):
        # Flush pending paragraph
        flush_paragraph(para_buf)
        table_buf.append(ln)
        i += 1
        continue
    elif table_buf:
        # End of table
        render_table(parse_table(table_buf))
        table_buf = []
        # fall through to process current line normally

    # List item
    m = re.match(r"^(\s*)([-*+]|\d+\.)\s+(.*)$", ln)
    if m:
        flush_paragraph(para_buf)
        indent_spaces = len(m.group(1))
        bullet = "*" if not m.group(2).endswith(".") else m.group(2)
        text = m.group(3)
        indent = (indent_spaces // 2) * 6
        ensure_space(6)
        set_font(size=10)
        prefix = (" " * indent) + (bullet + "  ")
        prefix = prefix.encode("latin-1", "replace").decode("latin-1")
        text = text.encode("latin-1", "replace").decode("latin-1")
        pdf.set_x(pdf.l_margin + indent)
        pdf.multi_cell(PAGE_W - indent, 5.0, prefix + text)
        i += 1
        continue

    # Blockquote
    m = re.match(r"^>\s?(.*)$", ln)
    if m:
        flush_paragraph(para_buf)
        text = m.group(1)
        ensure_space(6)
        set_font(size=10, style="I")
        pdf.set_x(pdf.l_margin + 6)
        pdf.multi_cell(PAGE_W - 6, 5.0, text)
        i += 1
        continue

    # Blank line ends paragraph
    if ln.strip() == "":
        flush_paragraph(para_buf)
        i += 1
        continue

    # Plain paragraph line
    para_buf.append(ln.strip())
    i += 1

# Flush any leftovers
flush_paragraph(para_buf)
if table_buf:
    render_table(parse_table(table_buf))
if in_code:
    flush_code(code_buf)

pdf.output(PDF_PATH)
print(f"Wrote {PDF_PATH}")
print(f"Pages: {pdf.pages_count}")