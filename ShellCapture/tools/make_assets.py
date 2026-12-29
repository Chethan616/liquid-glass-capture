"""Writes our own sample files: a 6-page text PDF with an outline and a note, and a PNG.
Usage: python3 make_assets.py <out dir>   (standard library only)"""
import sys, os, zlib, struct

out = sys.argv[1]
os.makedirs(out, exist_ok=True)


def esc(s):
    return s.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


WORDS = ("The budget for the quarter covers travel, rent and the new office. Each team reports its "
         "spending at the end of the month, and the review keeps the plan on track for the year.").split()


def page_stream(k):
    lines = ["BT /F1 26 Tf 72 712 Td (" + esc(f"Report 2026, part {k + 1}") + ") Tj ET"]
    y, w = 670, 0
    text = []
    for i in range(420):
        text.append(WORDS[(i + k * 7) % len(WORDS)])
    row = []
    for word in text:
        row.append(word)
        if len(" ".join(row)) > 88:
            lines.append(f"BT /F1 11 Tf 72 {y} Td (" + esc(" ".join(row)) + ") Tj ET")
            row, y = [], y - 16
            if y < 80:
                break
    return "\n".join(lines).encode("latin-1")


def make_pdf(path, pages=6):
    objs = {}
    n_fixed = 7  # 1 catalog, 2 pages, 3 font, 4 outlines, 5-7 outline items
    page_ids = []
    nid = n_fixed + 1
    for k in range(pages):
        pid, cid, aid = nid, nid + 1, nid + 2
        nid += 3
        page_ids.append(pid)
        data = page_stream(k)
        annots = f" /Annots [{aid} 0 R]" if k == 0 else ""
        objs[pid] = f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents {cid} 0 R{annots} >>".encode()
        objs[cid] = b"<< /Length " + str(len(data)).encode() + b" >>\nstream\n" + data + b"\nendstream"
        objs[aid] = b"<< /Type /Annot /Subtype /Text /Rect [500 700 520 720] /Contents (Check the travel line) /T (Reviewer) /Open false >>"
    objs[1] = b"<< /Type /Catalog /Pages 2 0 R /Outlines 4 0 R /PageMode /UseOutlines >>"
    objs[2] = ("<< /Type /Pages /Kids [" + " ".join(f"{p} 0 R" for p in page_ids) + f"] /Count {pages} >>").encode()
    objs[3] = b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"
    objs[4] = b"<< /Type /Outlines /First 5 0 R /Last 7 0 R /Count 3 >>"
    titles = ["Summary", "Budget", "Next steps"]
    for i, t in enumerate(titles):
        oid = 5 + i
        prev = f" /Prev {oid - 1} 0 R" if i > 0 else ""
        nxt = f" /Next {oid + 1} 0 R" if i < 2 else ""
        objs[oid] = f"<< /Title ({t}) /Parent 4 0 R /Dest [{page_ids[i * 2]} 0 R /Fit]{prev}{nxt} >>".encode()
    buf = bytearray(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
    offsets = {}
    for i in range(1, nid):
        offsets[i] = len(buf)
        buf += f"{i} 0 obj\n".encode() + objs[i] + b"\nendobj\n"
    xref = len(buf)
    buf += f"xref\n0 {nid}\n0000000000 65535 f \n".encode()
    for i in range(1, nid):
        buf += f"{offsets[i]:010d} 00000 n \n".encode()
    buf += f"trailer\n<< /Size {nid} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    open(path, "wb").write(buf)


def make_png(path, w=1200, h=800):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r = 120 + int(100 * x / w)
            g = 150 + int(60 * y / h)
            b = 200 - int(80 * x / w)
            if (x - 800) ** 2 + (y - 380) ** 2 < 140 ** 2:
                r, g, b = 235, 205, 120
            raw += bytes((r, g, b))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    open(path, "wb").write(png)


make_pdf(os.path.join(out, "Report-2026.pdf"))
make_png(os.path.join(out, "Garden.png"))
print("assets ok")
