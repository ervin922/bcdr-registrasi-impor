"""Simulasi satu instance Flask, satu proses Waitress, beberapa thread."""

import json
import os
import re
from collections import defaultdict
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path
from threading import Lock
from uuid import UUID, uuid4

import psycopg
from flask import Flask, jsonify, render_template, request
from psycopg.rows import dict_row
from werkzeug.exceptions import HTTPException

app = Flask(__name__)
app.config.update(MAX_CONTENT_LENGTH=16384, TRUSTED_HOSTS=["localhost", "127.0.0.1"])
WIB = timezone(timedelta(hours=7))
LOG = Path("/var/log/registrasi/konfirmasi.jsonl")
SECRET = Path("/run/secrets/app_password")
LOCK = Lock()
TEXT = dict(
    nomor_dokumen=50,
    jenis_dokumen=50,
    referensi_invoice=50,
    referensi_bl_awb=50,
    uraian_barang=255,
    satuan=20,
)
FIELDS = ("id_transaksi", *TEXT, "jumlah_barang", "nilai_pajak_impor")
COLUMNS = ", ".join(FIELDS)  # Hanya nama kolom tetap, tanpa masukan pengguna.
SELECT = f"SELECT {COLUMNS}, waktu_registrasi FROM public.registrasi_dokumen"
INSERT = (
    f"INSERT INTO public.registrasi_dokumen ({COLUMNS}) VALUES ("
    + ", ".join(["%s"] * len(FIELDS))
    + ") RETURNING waktu_registrasi"
)


def now():
    return datetime.now(WIB).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3] + " WIB"


class Problem(Exception):
    def __init__(self, status, code=400):
        self.status, self.code = status, code


@app.errorhandler(Problem)
def problem(exc):
    return jsonify(status=exc.status), exc.code


@app.errorhandler(Exception)
def failure(exc):
    if isinstance(exc, HTTPException):
        return jsonify(status="PERMINTAAN_TIDAK_VALID"), exc.code
    # Jangan tampilkan pesan driver, kredensial, atau isi data pada respons.
    return jsonify(status="PERLU_VERIFIKASI"), 503


@app.after_request
def headers(response):
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Frame-Options"] = "DENY"
    return response


def check_id(value):
    try:
        uid = UUID(str(value))
        if uid.version == 4 and str(uid) == value:
            return value
    except ValueError:
        pass
    raise Problem("UUID_V4_TIDAK_VALID")


def normalize(raw):
    if not isinstance(raw, dict) or set(raw) != set(FIELDS):
        raise Problem("KOLOM_TIDAK_SESUAI")
    data = {"id_transaksi": check_id(raw["id_transaksi"])}
    for key, limit in TEXT.items():
        value = raw[key]
        if not isinstance(value, str) or not 1 <= len(value.strip()) <= limit or "\x00" in value:
            raise Problem("TIDAK_VALID_" + key)
        data[key] = value.strip()
    qty = str(raw["jumlah_barang"])
    if not re.fullmatch(r"[0-9]{1,10}", qty) or not 1 <= int(qty) <= 2147483647:
        raise Problem("JUMLAH_TIDAK_VALID")
    tax = str(raw["nilai_pajak_impor"])
    if not re.fullmatch(r"[0-9]{1,16}(\.[0-9]{1,2})?", tax):
        raise Problem("PAJAK_TIDAK_VALID")
    data.update(jumlah_barang=int(qty), nilai_pajak_impor=format(Decimal(tax), ".2f"))
    return data


def connect():
    return psycopg.connect(
        host=os.getenv("DB_HOST", "haproxy"),
        port=int(os.getenv("DB_PORT", "5432")),
        dbname="registrasi_impor",
        user="app_user",
        password=SECRET.read_text().strip(),
        connect_timeout=3,
        target_session_attrs="read-write",
        row_factory=dict_row,
        options="-c statement_timeout=5000 -c lock_timeout=2500 -c timezone=UTC",
        application_name="registrasi_flask",
    )


def row_data(row):
    return {
        **row,
        "id_transaksi": str(row["id_transaksi"]),
        "nilai_pajak_impor": format(row["nilai_pajak_impor"], ".2f"),
        "waktu_registrasi": row["waktu_registrasi"]
        .astimezone(WIB)
        .isoformat(timespec="microseconds"),
    }


def read_one(db, uid):
    row = db.execute(SELECT + " WHERE id_transaksi = %s", (UUID(uid),)).fetchone()
    return row_data(row) if row else None


def payload(record):
    return {key: record[key] for key in FIELDS}


def encode(record):
    return (json.dumps(record, ensure_ascii=False, allow_nan=False) + "\n").encode()


@contextmanager
def journal():
    # Host harus menyediakan file. Jangan membuat log kosong jika mount hilang.
    try:
        with LOG.open("r+b") as stream:
            entries = defaultdict(list)
            for line in stream:
                if not line.endswith(b"\n"):
                    raise ValueError
                item = json.loads(line)
                if (
                    not isinstance(item, dict)
                    or item.get("status") not in ("TERKONFIRMASI", "REKONSILIASI")
                    or set(item) != set(FIELDS) | {"status", "waktu_wib", "waktu_registrasi"}
                    or normalize(payload(item)) != payload(item)
                ):
                    raise ValueError
                datetime.strptime(item["waktu_wib"], "%Y-%m-%d %H:%M:%S.%f WIB")
                datetime.fromisoformat(item["waktu_registrasi"])
                entries[item["id_transaksi"]].append(item)
            # Ulangi sinkronisasi bila percobaan sebelumnya gagal setelah write.
            os.fsync(stream.fileno())
    except (OSError, ValueError, TypeError, KeyError, Problem):
        raise Problem("LOG_TIDAK_DAPAT_DIVERIFIKASI", 503) from None
    yield entries


def append_record(row, status):
    record = dict(row, status=status, waktu_wib=now())
    try:
        # Tanpa O_CREAT. Hanya tambahkan ke log yang sudah ada di host.
        with os.fdopen(os.open(LOG, os.O_WRONLY | os.O_APPEND), "ab") as stream:
            stream.write(encode(record))
            stream.flush()
            os.fsync(stream.fileno())
    except OSError:
        raise Problem("PERLU_REKONSILIASI", 503) from None
    return record


def classify(row, logs):
    if len(logs) > 1:
        return "PERLU_VERIFIKASI"
    if not row:
        return "HILANG" if logs else "TIDAK_DITEMUKAN"
    if not logs:
        return "PERLU_VERIFIKASI"
    return "UTUH" if all(logs[0][k] == v for k, v in row.items()) else "BERUBAH"


def snapshot(db, entries):
    # Arsip baru setiap kali. Rekonsiliasi tidak menimpa hasil awal.
    rows = defaultdict(list)
    for row in db.execute(SELECT):
        item = row_data(row)
        rows[item["id_transaksi"]].append(item)
    groups = {name: [] for name in ("UTUH", "HILANG", "DUPLIKAT", "BERUBAH", "PERLU_VERIFIKASI")}
    details = []
    for uid in sorted(set(entries) | set(rows)):
        found, logs = rows[uid], entries.get(uid, [])
        state = "DUPLIKAT" if len(found) > 1 else classify(found[0] if found else None, logs)
        groups[state].append(uid)
        details.append(dict(id_transaksi=uid, hasil=state, database=found, log=logs))
    name = f"perbandingan-{uuid4()}.json"
    report = dict(
        berkas=name,
        waktu_wib=now(),
        jumlah_database=sum(map(len, rows.values())),
        jumlah_asli=sum(x["status"] == "TERKONFIRMASI" for a in entries.values() for x in a),
        jumlah_rekonsiliasi=sum(x["status"] == "REKONSILIASI" for a in entries.values() for x in a),
        jumlah={k: len(v) for k, v in groups.items()},
        daftar=groups,
    )
    with (LOG.parent / name).open("xb") as out:
        out.write(encode(dict(report, rincian=details)))
        out.flush()
        os.fsync(out.fileno())
    return report


@app.get("/")
def index():
    return render_template("index.html")


@app.get("/api/registrasi")
def listing():
    with connect() as db:
        items = [
            row_data(r)
            for r in db.execute(SELECT + " ORDER BY waktu_registrasi DESC, id_transaksi")
        ]
    return jsonify(jumlah=len(items), data=items)


@app.get("/api/registrasi/<uid>")
def lookup(uid):
    check_id(uid)
    with LOCK, journal() as entries, connect() as db:
        row = read_one(db, uid)
        logs = entries.get(uid, [])
        state = classify(row, logs)
        return jsonify(status=state, database=row, log=logs), (
            404 if state == "TIDAK_DITEMUKAN" else 200
        )


@app.post("/api/perbandingan")
def compare():
    if not request.is_json or request.get_json() != {}:
        raise Problem("KIRIM_OBJEK_KOSONG")
    with LOCK, journal() as entries, connect() as db:
        return jsonify(snapshot(db, entries))


@app.post("/api/registrasi")
@app.post("/api/rekonsiliasi")
def save():
    # Satu kunci mencakup pemeriksaan, commit dan penulisan log.
    data = normalize(request.get_json())
    uid = data["id_transaksi"]
    repair = request.path == "/api/rekonsiliasi"
    with LOCK, journal() as entries, connect() as db:
        row = read_one(db, uid)
        logs = entries.get(uid, [])
        # Pemeriksaan ulang tidak boleh mengubah bukti konfirmasi asli.
        if len(logs) > 1:
            raise Problem("LOG_GANDA_PERLU_VERIFIKASI", 409)
        if row and payload(row) != data:
            raise Problem("KONFLIK_ISI", 409)
        if logs:
            if not row:
                raise Problem("HILANG_JANGAN_BUAT_ULANG", 409)
            if classify(row, logs) != "UTUH":
                raise Problem("BERUBAH_PERLU_VERIFIKASI", 409)
            return jsonify(logs[0]), 200
        if row:
            if not repair:
                raise Problem("PERLU_REKONSILIASI", 503)
            report = snapshot(db, entries)
            record = append_record(row, "REKONSILIASI")
            return jsonify(**record, bukti_awal=report["berkas"]), 200
        if repair:
            raise Problem("TIDAK_ADA_DATA_UNTUK_REKONSILIASI", 409)
        if any(
            x[k] == data[k]
            for records in entries.values()
            for x in records
            for k in ("nomor_dokumen", "referensi_bl_awb")
        ):
            raise Problem("REFERENSI_SUDAH_TERCATAT", 409)
        try:
            stamp = db.execute(INSERT, tuple(data[k] for k in FIELDS)).fetchone()
        except psycopg.errors.UniqueViolation:
            raise Problem("DUPLIKAT_PERIKSA_ID", 409) from None
        except (psycopg.DataError, psycopg.IntegrityError):
            raise Problem("DATA_DITOLAK") from None
        except psycopg.Error:
            raise Problem("INSERT_GAGAL", 500) from None
        try:
            # Kegagalan koneksi saat COMMIT dapat berarti hasil belum pasti.
            db.commit()
        except psycopg.Error as exc:
            if exc.sqlstate and exc.sqlstate[:2] in ("23", "40") and exc.sqlstate != "40003":
                raise Problem("COMMIT_GAGAL", 500) from None
            raise Problem("COMMIT_TIDAK_PASTI", 503) from None
        row = dict(
            data,
            waktu_registrasi=stamp["waktu_registrasi"]
            .astimezone(WIB)
            .isoformat(timespec="microseconds"),
        )
        return jsonify(append_record(row, "TERKONFIRMASI")), 201
