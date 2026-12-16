from fastapi import FastAPI, File, UploadFile, Form, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel
from PIL import Image
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
import mysql.connector
import smtplib
import random
import os
import io
import json
import time
import base64
import hashlib
from datetime import datetime
import requests

app = FastAPI()

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
UPLOADS_DIR = os.path.join(BASE_DIR, "uploads")
COMMUNITY_UPLOADS_DIR = os.path.join(UPLOADS_DIR, "community")

os.makedirs(UPLOADS_DIR, exist_ok=True)
os.makedirs(COMMUNITY_UPLOADS_DIR, exist_ok=True)

app.mount("/uploads", StaticFiles(directory=UPLOADS_DIR), name="uploads")

PUBLIC_BASE_URL = "http://10.4.89.111:8000"
VLM_PREDICT_URL = "https://api.tonematch.web.id/predict"
VLM_HEALTH_URL = "https://api.tonematch.web.id/health"

# =====================================================================
# KONFIGURASI EMAIL PENGIRIM OTP & 2FA
# =====================================================================
SMTP_HOST = "smtp.gmail.com"
SMTP_PORT = 465
SMTP_USER = "falconite43@gmail.com"
SMTP_PASSWORD = "ptnjflsgngqcigtg"  # Pastikan App Password aktif (tidak dicabut Google)
SMTP_FROM_NAME = "ToneMatch Security"

# Penyimpanan sementara kode OTP/2FA di memori server: { email: {"code": "123456", "exp": timestamp} }
OTP_STORE: dict[str, dict] = {}


def get_db_connection():
    return mysql.connector.connect(
        host="localhost",
        user="tonematch_user",
        password="password123",
        database="tonematch_db"
    )


def hash_password(password: str) -> str:
    return hashlib.sha256(password.encode()).hexdigest()


def send_otp_email(recipient_email: str, otp_code: str, purpose: str = "signup"):
    is_signup = purpose == "signup"
    subject = (
        "Kode Verifikasi Pendaftaran ToneMatch"
        if is_signup
        else "Kode Autentikasi 2FA Login ToneMatch"
    )

    html_body = f"""
    <div style="font-family: Arial, sans-serif; max-width: 480px; margin: auto; padding: 24px; border-radius: 16px; background: #FFF0F5; color: #4A2333;">
        <h2 style="color: #E91E63; margin-top: 0;">ToneMatch</h2>
        <p>Halo,</p>
        <p>Gunakan kode verifikasi 6 digit berikut untuk menyelesaikan proses {"pendaftaran akun baru" if is_signup else "login Autentikasi Dua Faktor (2FA)"} Anda:</p>
        <div style="font-size: 32px; font-weight: bold; letter-spacing: 8px; text-align: center; padding: 16px; background: #ffffff; border-radius: 12px; color: #E91E63; margin: 20px 0;">
            {otp_code}
        </div>
        <p style="font-size: 12px; color: #7A5C61;">Kode ini berlaku selama 5 menit. Jangan bagikan kode ini kepada siapa pun.</p>
    </div>
    """

    msg = MIMEMultipart("alternative")
    msg["Subject"] = subject
    msg["From"] = f"{SMTP_FROM_NAME} <{SMTP_USER}>"
    msg["To"] = recipient_email
    msg.attach(MIMEText(html_body, "html"))

    clean_pw = SMTP_PASSWORD.replace(" ", "").strip()
    try:
        with smtplib.SMTP_SSL(SMTP_HOST, 465, timeout=15) as server:
            server.login(SMTP_USER, clean_pw)
            server.sendmail(SMTP_USER, recipient_email, msg.as_string())
        print(f"[SMTP SUCCESS] Email OTP terkirim ke {recipient_email} via SSL 465")
    except Exception as ssl_err:
        print(f"[SMTP PORT 465 NOTICE] {ssl_err} -> Mencoba fallback ke port 587...")
        with smtplib.SMTP(SMTP_HOST, 587, timeout=15) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            server.login(SMTP_USER, clean_pw)
            server.sendmail(SMTP_USER, recipient_email, msg.as_string())
        print(f"[SMTP SUCCESS] Email OTP terkirim ke {recipient_email} via STARTTLS 587")


def generate_and_dispatch_otp(email: str, purpose: str = "signup") -> str:
    email_clean = email.strip().lower()
    otp_code = f"{random.randint(100000, 999999)}"
    OTP_STORE[email_clean] = {
        "code": otp_code,
        "exp": time.time() + 300,
        "purpose": purpose,
    }
    print(f"[OTP {purpose.upper()}] {email_clean} -> {otp_code}")

    if SMTP_USER and SMTP_PASSWORD:
        send_otp_email(email_clean, otp_code, purpose)
    return otp_code


def normalize_relative_media_path(path_val: str | None) -> str | None:
    if not path_val:
        return None
    clean = str(path_val).strip()
    if not clean:
        return None
    if clean.startswith("http://") or clean.startswith("https://") or clean.startswith("data:"):
        return clean

    clean = clean.lstrip("/")
    if not clean.startswith("uploads/"):
        clean = f"uploads/{clean}"
    return clean


def build_full_media_url(path_val: str | None, request: Request | None = None) -> str | None:
    rel = normalize_relative_media_path(path_val)
    if not rel:
        return None
    if rel.startswith("http://") or rel.startswith("https://") or rel.startswith("data:"):
        return rel
    base = str(request.base_url).rstrip("/") if request else PUBLIC_BASE_URL
    return f"{base}/{rel}"


class RegisterRequest(BaseModel):
    name: str
    email: str
    password: str
    require_otp: bool = True


class LoginRequest(BaseModel):
    email: str
    password: str


class SendOtpRequest(BaseModel):
    email: str
    purpose: str = "signup"
    uid: str | None = None


class VerifyOtpRequest(BaseModel):
    email: str
    otp: str | None = None
    code: str | None = None
    challenge_token: str | None = None
    uid: str | None = None


class Toggle2faRequest(BaseModel):
    enabled: bool
    email: str | None = None


class ProductCreate(BaseModel):
    product_name: str
    brand: str
    price: float
    undertone: str
    image_url: str | None = None


class ScrapeRequest(BaseModel):
    brand: str


def _ensure_column(cursor, table_name: str, column_name: str, column_def: str):
    cursor.execute(f"SHOW COLUMNS FROM {table_name} LIKE '{column_name}'")
    if not cursor.fetchone():
        cursor.execute(f"ALTER TABLE {table_name} ADD COLUMN {column_name} {column_def}")


def init_db():
    try:
        conn = get_db_connection()
        cursor = conn.cursor()

        try:
            cursor.execute("ALTER TABLE users MODIFY COLUMN role ENUM('super_admin', 'admin', 'user') DEFAULT 'user'")
        except Exception as e:
            print(f"Role column notice: {e}")

        try:
            cursor.execute("ALTER TABLE classification_histories MODIFY COLUMN detected_undertone VARCHAR(50) NOT NULL DEFAULT 'neutral'")
        except Exception as e:
            print(f"History column notice: {e}")

        _ensure_column(cursor, "users", "avatar_url", "VARCHAR(255)")
        _ensure_column(cursor, "users", "password", "VARCHAR(255)")
        _ensure_column(cursor, "users", "two_factor_enabled", "TINYINT(1) DEFAULT 0")
        _ensure_column(cursor, "users", "is_verified", "TINYINT(1) DEFAULT 1")

        default_pw = hash_password("admin123")
        cursor.execute("SELECT uid FROM users WHERE email = 'test@tonematch.app'")
        row_by_email = cursor.fetchone()

        if row_by_email:
            cursor.execute(
                "UPDATE users SET role = 'super_admin', password = %s WHERE email = 'test@tonematch.app'",
                (default_pw,)
            )
        else:
            cursor.execute("SELECT uid FROM users WHERE uid = 'usr_dummy_01'")
            if cursor.fetchone():
                cursor.execute(
                    "UPDATE users SET email = 'test@tonematch.app', name = 'Alvito Aryo', role = 'super_admin', password = %s WHERE uid = 'usr_dummy_01'",
                    (default_pw,)
                )
            else:
                cursor.execute(
                    "INSERT INTO users (uid, email, name, password, role) VALUES (%s, %s, %s, %s, %s)",
                    ('usr_dummy_01', 'test@tonematch.app', 'Alvito Aryo', default_pw, 'super_admin')
                )

        cursor.execute("""
            CREATE TABLE IF NOT EXISTS makeup_products (
                product_id INT AUTO_INCREMENT PRIMARY KEY,
                name VARCHAR(255) NOT NULL,
                brand VARCHAR(255),
                price DECIMAL(10,2) DEFAULT 0,
                target_undertone VARCHAR(50) DEFAULT 'warm',
                image_url TEXT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """)
        _ensure_column(cursor, "makeup_products", "image_url", "TEXT")

        cursor.execute("""
            CREATE TABLE IF NOT EXISTS favorite_products (
                favorite_id VARCHAR(128) PRIMARY KEY,
                user_id VARCHAR(128),
                product_id INT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """)

        cursor.execute("""
            CREATE TABLE IF NOT EXISTS community_posts (
                post_id VARCHAR(128) PRIMARY KEY,
                user_uid VARCHAR(128) NOT NULL,
                author_name VARCHAR(255) NOT NULL DEFAULT 'Pengguna ToneMatch',
                post_type VARCHAR(50) NOT NULL DEFAULT 'report_card',
                undertone VARCHAR(50) NOT NULL DEFAULT 'NEUTRAL',
                title VARCHAR(255) NOT NULL,
                description TEXT,
                items_json LONGTEXT,
                opacity FLOAT DEFAULT 0.80,
                image_url TEXT,
                likes_count INT DEFAULT 0,
                liked_by_json LONGTEXT,
                saved_by_json LONGTEXT,
                comments_json LONGTEXT,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """)

        _ensure_column(cursor, "community_posts", "items_json", "LONGTEXT")
        _ensure_column(cursor, "community_posts", "opacity", "FLOAT DEFAULT 0.80")
        _ensure_column(cursor, "community_posts", "image_url", "TEXT")
        _ensure_column(cursor, "community_posts", "likes_count", "INT DEFAULT 0")
        _ensure_column(cursor, "community_posts", "liked_by_json", "LONGTEXT")
        _ensure_column(cursor, "community_posts", "saved_by_json", "LONGTEXT")
        _ensure_column(cursor, "community_posts", "comments_json", "LONGTEXT")

        cursor.execute("UPDATE classification_histories SET image_url = TRIM(LEADING '/' FROM image_url) WHERE image_url LIKE '/uploads/%'")
        cursor.execute("UPDATE community_posts SET image_url = TRIM(LEADING '/' FROM image_url) WHERE image_url LIKE '/uploads/%'")
        cursor.execute("UPDATE users SET avatar_url = TRIM(LEADING '/' FROM avatar_url) WHERE avatar_url LIKE '/uploads/%'")

        conn.commit()
        cursor.close()
        conn.close()
    except Exception as e:
        print(f"Init DB Notice: {e}")


init_db()


# =====================================================================
# FUNGSI SMART FACE CROP & ANALISIS KESEIMBANGAN UNDERTONE
# =====================================================================
def crop_center_face_and_analyze_skin(image_bytes: bytes):
    img = Image.open(io.BytesIO(image_bytes)).convert("RGB")
    w, h = img.size

    face_crop = img.crop((int(w * 0.22), int(h * 0.20), int(w * 0.78), int(h * 0.78)))
    crop_buffer = io.BytesIO()
    face_crop.save(crop_buffer, format="JPEG", quality=90)
    cropped_bytes = crop_buffer.getvalue()

    skin_patch = img.crop((int(w * 0.32), int(h * 0.32), int(w * 0.68), int(h * 0.68)))
    skin_small = skin_patch.resize((60, 60))
    pixels = list(skin_small.getdata())

    warm_score = 0.0
    cool_score = 0.0
    valid_skin_pixels = 0

    for r, g, b in pixels:
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        if 55 < lum < 235 and r > g and r > b:
            valid_skin_pixels += 1
            yellow_index = (r + g) / 2.0 - b
            pink_index = (r - g) * 1.35
            warm_score += yellow_index
            cool_score += pink_index

    if valid_skin_pixels > 0:
        avg_warm = warm_score / valid_skin_pixels
        avg_cool = cool_score / valid_skin_pixels
        diff_ratio = (avg_warm - (avg_cool * 1.45))
        if abs(diff_ratio) <= 12.0:
            skin_tone_hint = "neutral"
        elif diff_ratio > 12.0:
            skin_tone_hint = "warm"
        else:
            skin_tone_hint = "cool"
    else:
        skin_tone_hint = "neutral"

    return cropped_bytes, skin_tone_hint


# =====================================================================
# ENDPOINT AUTENTIKASI (REGISTER, OTP, 2FA & LOGIN)
# =====================================================================
@app.post("/api/v1/auth/register")
async def register_user(req: RegisterRequest):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        email_clean = req.email.strip().lower()
        cursor.execute("SELECT uid FROM users WHERE LOWER(email) = %s", (email_clean,))
        if cursor.fetchone():
            cursor.close()
            conn.close()
            return JSONResponse(status_code=400, content={"success": False, "error": "Email sudah terdaftar! Silakan login."})

        new_uid = f"usr_{int(time.time())}"
        hashed_pw = hash_password(req.password.strip())

        cursor.execute(
            "INSERT INTO users (uid, name, email, password, role, two_factor_enabled, is_verified) VALUES (%s, %s, %s, %s, 'user', 0, 0)",
            (new_uid, req.name.strip(), email_clean, hashed_pw)
        )
        conn.commit()
        cursor.close()
        conn.close()

        # Langsung buat dan kirim OTP ke email pendaftar
        try:
            generate_and_dispatch_otp(email_clean, purpose="signup")
        except Exception as mail_err:
            print(f"[REGISTER OTP ERROR] Gagal kirim email ke {email_clean}: {mail_err}")
            return JSONResponse(
                status_code=500,
                content={"success": False, "error": f"Akun dibuat, tetapi gagal mengirim email OTP: {str(mail_err)}"}
            )

        user_data = {
            "uid": new_uid,
            "name": req.name.strip(),
            "email": email_clean,
            "role": "user",
            "avatar_url": None,
            "two_factor_enabled": False
        }
        return {
            "success": True,
            "requires_otp": True,
            "message": "Akun dibuat! Silakan masukkan kode OTP yang dikirim ke email Anda.",
            "data": user_data
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/auth/send-otp")
@app.post("/api/v1/auth/2fa/send")
async def api_send_otp(req: SendOtpRequest):
    try:
        email_clean = req.email.strip().lower()
        if not email_clean:
            return JSONResponse(status_code=400, content={"success": False, "error": "Email wajib diisi"})

        generate_and_dispatch_otp(email_clean, purpose=req.purpose)
        return {"success": True, "message": f"Kode verifikasi dikirim ke {email_clean}"}
    except Exception as e:
        print(f"[SEND OTP ERROR] {e}")
        return JSONResponse(status_code=500, content={"success": False, "error": f"Gagal mengirim OTP: {str(e)}"})


@app.post("/api/v1/auth/verify-otp")
@app.post("/api/v1/auth/2fa/verify")
async def api_verify_otp(req: VerifyOtpRequest, request: Request):
    try:
        email_clean = req.email.strip().lower()
        input_code = (req.otp or req.code or "").strip()

        record = OTP_STORE.get(email_clean)
        if not record:
            return JSONResponse(status_code=400, content={"success": False, "error": "Kode OTP tidak ditemukan. Tekan Kirim Ulang."})

        if time.time() > record["exp"]:
            OTP_STORE.pop(email_clean, None)
            return JSONResponse(status_code=400, content={"success": False, "error": "Kode OTP sudah kedaluwarsa. Tekan Kirim Ulang."})

        if record["code"] != input_code:
            return JSONResponse(status_code=400, content={"success": False, "error": "Kode verifikasi salah!"})

        OTP_STORE.pop(email_clean, None)

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("UPDATE users SET is_verified = 1 WHERE LOWER(email) = %s", (email_clean,))
        conn.commit()

        cursor.execute("SELECT uid, name, email, role, avatar_url, two_factor_enabled FROM users WHERE LOWER(email) = %s", (email_clean,))
        user = cursor.fetchone()
        cursor.close()
        conn.close()

        if user:
            user['avatar_url'] = normalize_relative_media_path(user.get('avatar_url'))
            user['full_avatar_url'] = build_full_media_url(user.get('avatar_url'), request)
            user['two_factor_enabled'] = bool(user.get('two_factor_enabled'))

        return {"success": True, "message": "Verifikasi berhasil!", "data": user or {"email": email_clean}}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/users/{user_id}/2fa")
async def toggle_user_2fa(user_id: str, req: Toggle2faRequest):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        val = 1 if req.enabled else 0
        cursor.execute("UPDATE users SET two_factor_enabled = %s WHERE uid = %s", (val, user_id))
        conn.commit()
        cursor.close()
        conn.close()
        return {
            "success": True,
            "two_factor_enabled": req.enabled,
            "message": "Autentikasi 2FA diaktifkan!" if req.enabled else "Autentikasi 2FA dinonaktifkan."
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/auth/login")
async def login_user(req: LoginRequest, request: Request):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        email_clean = req.email.strip().lower()
        hashed_pw = hash_password(req.password.strip())

        _ensure_column(cursor, "users", "password", "VARCHAR(255)")
        _ensure_column(cursor, "users", "two_factor_enabled", "TINYINT(1) DEFAULT 0")
        conn.commit()

        if email_clean == "test@tonematch.app" and req.password.strip() == "admin123":
            cursor.execute("SELECT uid, name, email, role, avatar_url, two_factor_enabled FROM users WHERE email = %s", (email_clean,))
            admin_user = cursor.fetchone()
            if not admin_user:
                cursor.execute("SELECT uid FROM users WHERE uid = 'usr_dummy_01'")
                if cursor.fetchone():
                    cursor.execute(
                        "UPDATE users SET email = %s, role = 'super_admin', password = %s WHERE uid = 'usr_dummy_01'",
                        (email_clean, hashed_pw)
                    )
                else:
                    cursor.execute(
                        "INSERT INTO users (uid, name, email, password, role) VALUES ('usr_dummy_01', 'Alvito Aryo', %s, %s, 'super_admin')",
                        (email_clean, hashed_pw)
                    )
                conn.commit()
                cursor.execute("SELECT uid, name, email, role, avatar_url, two_factor_enabled FROM users WHERE email = %s", (email_clean,))
                admin_user = cursor.fetchone()
            else:
                cursor.execute("UPDATE users SET role = 'super_admin', password = %s WHERE email = %s", (hashed_pw, email_clean))
                conn.commit()
                admin_user['role'] = 'super_admin'

            is_2fa = bool(admin_user.get('two_factor_enabled'))
            admin_user['two_factor_enabled'] = is_2fa
            admin_user['avatar_url'] = normalize_relative_media_path(admin_user.get('avatar_url'))
            admin_user['full_avatar_url'] = build_full_media_url(admin_user.get('avatar_url'), request)
            cursor.close()
            conn.close()

            if is_2fa:
                try:
                    generate_and_dispatch_otp(email_clean, purpose="2fa")
                except Exception as mail_err:
                    return JSONResponse(status_code=500, content={"success": False, "error": f"Gagal mengirim kode 2FA: {str(mail_err)}"})

            return {
                "success": True,
                "requires_2fa": is_2fa,
                "message": f"Selamat datang Super Admin, {admin_user['name']}!",
                "data": admin_user
            }

        cursor.execute("SELECT uid, name, email, role, avatar_url, password, two_factor_enabled FROM users WHERE LOWER(email) = %s", (email_clean,))
        user = cursor.fetchone()

        if not user:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=401, content={"success": False, "error": "Email tidak ditemukan! Silakan daftar akun terlebih dahulu."})

        if user.get("password") and user["password"] != hashed_pw:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=401, content={"success": False, "error": "Password yang Anda masukkan salah!"})

        if not user.get("password"):
            cursor.execute("UPDATE users SET password = %s WHERE uid = %s", (hashed_pw, user["uid"]))
            conn.commit()

        user.pop("password", None)
        is_2fa = bool(user.get('two_factor_enabled'))
        user['two_factor_enabled'] = is_2fa
        user['avatar_url'] = normalize_relative_media_path(user.get('avatar_url'))
        user['full_avatar_url'] = build_full_media_url(user.get('avatar_url'), request)
        cursor.close()
        conn.close()

        # Langsung kirim OTP jika user mengaktifkan 2FA
        if is_2fa:
            try:
                generate_and_dispatch_otp(email_clean, purpose="2fa")
            except Exception as mail_err:
                return JSONResponse(status_code=500, content={"success": False, "error": f"Gagal mengirim kode 2FA: {str(mail_err)}"})

        return {
            "success": True,
            "requires_2fa": is_2fa,
            "message": f"Selamat datang kembali, {user['name']}!",
            "data": user
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


# =====================================================================
# SMART IMAGE MATCHER & KATALOG PRODUK
# =====================================================================
CATEGORY_IMAGES = {
    "lip_matte": "https://images.unsplash.com/photo-1586495777744-4413f21062fa?auto=format&fit=crop&w=600&q=80",
    "lip_tint": "https://images.unsplash.com/photo-1631214524020-7e18db9a8f92?auto=format&fit=crop&w=600&q=80",
    "lip_gloss": "https://images.unsplash.com/photo-1591360236480-4ed861025fa1?auto=format&fit=crop&w=600&q=80",
    "foundation": "https://images.unsplash.com/photo-1631730359585-38a4935cbec4?auto=format&fit=crop&w=600&q=80",
    "cushion": "https://images.unsplash.com/photo-1596462502278-27bfdc403348?auto=format&fit=crop&w=600&q=80",
    "powder": "https://images.unsplash.com/photo-1512207736890-6ffed8a84e8d?auto=format&fit=crop&w=600&q=80",
    "concealer": "https://images.unsplash.com/photo-1599733589046-10c005739ef9?auto=format&fit=crop&w=600&q=80",
    "blush": "https://images.unsplash.com/photo-1522338242992-e1a54906a8da?auto=format&fit=crop&w=600&q=80",
    "eyeshadow": "https://images.unsplash.com/photo-1583241800698-e8ab01830a07?auto=format&fit=crop&w=600&q=80",
    "eyeliner": "https://images.unsplash.com/photo-1631729371254-42c2892f0e6e?auto=format&fit=crop&w=600&q=80",
    "mascara": "https://images.unsplash.com/photo-1590156221187-1710315f710b?auto=format&fit=crop&w=600&q=80",
    "bronzer": "https://images.unsplash.com/photo-1515688594390-b649af70d282?auto=format&fit=crop&w=600&q=80",
    "serum": "https://images.unsplash.com/photo-1620916566398-39f1143ab7be?auto=format&fit=crop&w=600&q=80",
    "moisturizer": "https://images.unsplash.com/photo-1556228720-195a672e8a03?auto=format&fit=crop&w=600&q=80",
    "sunscreen": "https://images.unsplash.com/photo-1556228578-0d85b1a4d571?auto=format&fit=crop&w=600&q=80",
}


def get_accurate_product_image(product_name: str, product_type: str = "") -> str:
    text = f"{product_name} {product_type}".lower()
    if any(k in text for k in ["tint", "stain", "jelly", "totem", "liptint"]):
        return CATEGORY_IMAGES["lip_tint"]
    if any(k in text for k in ["gloss", "plump", "oil", "balm", "glaze", "serum lip"]):
        return CATEGORY_IMAGES["lip_gloss"]
    if any(k in text for k in ["lip", "matte", "velvet", "rouge", "cream", "bullet", "crayon", "lip paint"]):
        return CATEGORY_IMAGES["lip_matte"]
    if any(k in text for k in ["cushion", "mesh", "pact", "skincover"]):
        return CATEGORY_IMAGES["cushion"]
    if any(k in text for k in ["foundation", "skin tint", "bb cream", "cc cream", "base", "mousse"]):
        return CATEGORY_IMAGES["foundation"]
    if any(k in text for k in ["powder", "compact", "loose", "setting", "blur", "two way cake"]):
        return CATEGORY_IMAGES["powder"]
    if any(k in text for k in ["concealer", "corrector", "eraser"]):
        return CATEGORY_IMAGES["concealer"]
    if any(k in text for k in ["blush", "cheek", "flush", "tame"]):
        return CATEGORY_IMAGES["blush"]
    if any(k in text for k in ["eyeshadow", "palette", "quad", "shadow"]):
        return CATEGORY_IMAGES["eyeshadow"]
    if any(k in text for k in ["brow", "eyebrow", "liner", "eyeliner", "pencil", "pen", "kohl"]):
        return CATEGORY_IMAGES["eyeliner"]
    if any(k in text for k in ["mascara", "lash"]):
        return CATEGORY_IMAGES["mascara"]
    if any(k in text for k in ["bronzer", "contour", "highlight", "glow", "illuminator"]):
        return CATEGORY_IMAGES["bronzer"]
    if any(k in text for k in ["sunscreen", "sun", "spf", "uv", "holyshield"]):
        return CATEGORY_IMAGES["sunscreen"]
    if any(k in text for k in ["moisturizer", "gel", "ceramide", "barrier", "water cream"]):
        return CATEGORY_IMAGES["moisturizer"]
    if any(k in text for k in ["serum", "toner", "essence", "ampoule", "drop"]):
        return CATEGORY_IMAGES["serum"]
    return CATEGORY_IMAGES["cushion"]


def determine_undertone(product_name: str, index: int = 0) -> str:
    name_lower = product_name.lower()
    warm_keywords = ['warm', 'golden', 'honey', 'peach', 'tan', 'amber', 'caramel', 'yellow', 'sand', 'bronze', 'coral', 'terracotta', 'butter', 'autumn', 'ginger', 'chai', 'cinnamon', 'toast', 'apricot', 'papaya', 'spiced', 'pumpkin', 'brick', 'chili', 'sunset', 'sunlit', 'copper', 'sienna', 'ochre']
    cool_keywords = ['cool', 'pink', 'rose', 'blue', 'fair', 'porcelain', 'ash', 'ruby', 'berry', 'magenta', 'plum', 'mauve', 'cherry', 'lilac', 'wine', 'crimson', 'fuchsia', 'orchid', 'cranberry', 'mulberry', 'sangria', 'vampy', 'maroon', 'sakura', 'lavender', 'icy', 'pearl', 'amethyst']
    neutral_keywords = ['neutral', 'ivory', 'natural', 'nude', 'buff', 'classic', 'medium', 'universal', 'beige', 'vanilla', 'linen', 'oat', 'cashew', 'almond', 'clear', 'translucent', 'rosewood', 'taupe', 'cashmere', 'mocha', 'truffle', 'latte', 'peony', 'fig', 'cocoa', 'walnut', 'espresso', 'black', 'charcoal']

    for kw in warm_keywords:
        if kw in name_lower:
            return 'warm'
    for kw in cool_keywords:
        if kw in name_lower:
            return 'cool'
    for kw in neutral_keywords:
        if kw in name_lower:
            return 'neutral'

    distribution = ['warm', 'cool', 'neutral']
    return distribution[index % len(distribution)]


EXTENDED_CATALOGS = {
    "instaperfect": [
        ("Skincover Air Cushion W11 Warm Ivory", 179000.0, "warm", "cushion"),
        ("Skincover Air Cushion W22 Warm Beige", 179000.0, "warm", "cushion"),
        ("Skincover Air Cushion C12 Cool Ivory", 179000.0, "cool", "cushion"),
        ("Skincover Air Cushion N21 Neutral Beige", 179000.0, "neutral", "cushion"),
        ("Mineralight Matte Cushion W10 Warm Honey", 175000.0, "warm", "cushion"),
        ("Mineralight Matte Cushion C20 Cool Rose", 175000.0, "cool", "cushion"),
        ("Mineralight Matte Cushion N30 Natural", 175000.0, "neutral", "cushion"),
        ("Matte Fit Powder Foundation W10 Warm Beige", 145000.0, "warm", "powder"),
        ("Matte Fit Powder Foundation C20 Cool Ivory", 145000.0, "cool", "powder"),
        ("Mattifying Pore Primer", 115000.0, "neutral", "foundation"),
        ("City Blush Blusher Click 01 Spiffy", 105000.0, "warm", "blush"),
        ("City Blush Blusher Click 02 Nice", 105000.0, "cool", "blush"),
        ("Gloss Chic Lip Crayon 01 Rhythm", 95000.0, "warm", "lip_matte"),
        ("Gloss Chic Lip Crayon 03 Soul", 95000.0, "cool", "lip_matte"),
        ("Everlast Intense Matte Liquid Lip 01 Fierce", 109000.0, "cool", "lip_matte"),
        ("Everlast Intense Matte Liquid Lip 03 Inspiring", 109000.0, "warm", "lip_matte"),
        ("Highlight Matte Concealer 01 Fair", 98000.0, "cool", "concealer"),
        ("Highlight Matte Concealer 02 Beige", 98000.0, "warm", "concealer"),
        ("Spotlight Chromatic Eye Palette", 155000.0, "neutral", "eyeshadow"),
        ("Genfix Waterproof Brow Styler", 99000.0, "neutral", "eyeliner"),
        ("Hyperliquid Eyeliner", 92000.0, "neutral", "eyeliner"),
    ],
    "wardah": [
        ("Colorfit Velvet Matte Lip Mousse 02 Joyful Orange", 73000.0, "warm", "lip_matte"),
        ("Colorfit Velvet Matte Lip Mousse 01 Brown Dreamer", 73000.0, "neutral", "lip_matte"),
        ("Colorfit Velvet Matte Lip Mousse 04 Pink Sweetheart", 73000.0, "cool", "lip_matte"),
        ("Colorfit Last All Day Lip Paint 07 Brick On", 69000.0, "warm", "lip_matte"),
        ("Glasting Liquid Lip 01 Rouge Flare", 93000.0, "cool", "lip_gloss"),
        ("Glasting Liquid Lip 03 Dazzle Maple", 93000.0, "warm", "lip_gloss"),
        ("Exclusive Liquid Foundation 03 Sandy Beige", 85500.0, "warm", "foundation"),
        ("Exclusive Liquid Foundation 01 Light Beige", 85500.0, "cool", "foundation"),
        ("Colorfit Perfect Glow Cushion 22N Light Ivory", 115000.0, "neutral", "cushion"),
        ("Colorfit Perfect Glow Cushion 32W Neutral Beige", 115000.0, "warm", "cushion"),
        ("Colorfit Fresh Matte Lip Ink 05 Berry Hype", 65000.0, "cool", "lip_tint"),
        ("Lightening Matte Powder 02 Beige", 40000.0, "warm", "powder"),
        ("Colorfit Cream Blush 01 Sand Coral", 53000.0, "warm", "blush"),
        ("Colorfit Cream Blush 02 Merry Mauve", 53000.0, "cool", "blush"),
        ("Colorfit Quad Eye Palette Brunette Dawn", 95000.0, "warm", "eyeshadow"),
        ("EyeXpert Optimum Hi-Black Liner", 78000.0, "neutral", "eyeliner"),
    ],
    "emina": [
        ("Creamatte Lip Cream 03 Mauvelous", 47500.0, "cool", "lip_matte"),
        ("Creamatte Lip Cream 10 Starfish Peach", 47500.0, "warm", "lip_matte"),
        ("Creamatte Lip Cream 01 Chocolava", 47500.0, "neutral", "lip_matte"),
        ("Magic Potion Lip Tint 01 Scarlet", 46000.0, "cool", "lip_tint"),
        ("Magic Potion Lip Tint 03 Smitten", 46000.0, "warm", "lip_tint"),
        ("Glossy Stain Lip Tint 01 Autumn Bell", 52000.0, "cool", "lip_tint"),
        ("Bare With Me Mineral Cushion 02 Natural", 126000.0, "neutral", "cushion"),
        ("Bare With Me Mineral Cushion 03 Caramel", 126000.0, "warm", "cushion"),
        ("Daily Matte Loose Powder Warm Beige", 38000.0, "warm", "powder"),
        ("Cheek Lit Pressed Blush Pink", 41000.0, "cool", "blush"),
        ("Cheek Lit Pressed Blush Peach", 41000.0, "warm", "blush"),
        ("Pop Rouge Pressed Eye Shadow Romantic", 44000.0, "cool", "eyeshadow"),
    ],
    "somethinc": [
        ("Copy Paste Breathable Mesh Cushion C01 Perle", 185900.0, "cool", "cushion"),
        ("Copy Paste Breathable Mesh Cushion W01 Bijoux", 185900.0, "warm", "cushion"),
        ("Copy Paste Breathable Mesh Cushion N01 Nina", 185900.0, "neutral", "cushion"),
        ("Hooman Breathable UV Cushion Cover W02 Coco", 189000.0, "warm", "cushion"),
        ("Ombrella Lip Totem Tint Noble Rose", 59000.0, "cool", "lip_tint"),
        ("Ombrella Lip Totem Tint Salmon Peach", 59000.0, "warm", "lip_tint"),
        ("Checkmatte Transferproof Lipstick 02 Bishop", 99000.0, "neutral", "lip_matte"),
        ("Checkmatte Transferproof Lipstick 06 Queen", 99000.0, "cool", "lip_matte"),
        ("Under Control HD Blur Loose Powder Warm", 115000.0, "warm", "powder"),
        ("Tamago Airy Blush Molly Pink", 79000.0, "cool", "blush"),
        ("Tamago Airy Blush Maiden Coral", 79000.0, "warm", "blush"),
        ("The Nobles Eyeshadow Palette Vol 1", 139000.0, "neutral", "eyeshadow"),
        ("Forever Stay Waterproof Liquid Eyeliner Black", 69000.0, "neutral", "eyeliner"),
    ],
    "make over": [
        ("Powerstay 24H Weightless Liquid Foundation W22 Warm Ivory", 178000.0, "warm", "foundation"),
        ("Powerstay 24H Weightless Liquid Foundation C21 Pink Ivory", 178000.0, "cool", "foundation"),
        ("Powerstay 24H Weightless Liquid Foundation N30 Natural Beige", 178000.0, "neutral", "foundation"),
        ("Hydrastay Lite Glow Cushion W33 Honey Beige", 215000.0, "warm", "cushion"),
        ("Hydrastay Lite Glow Cushion C21 Pink Ivory", 215000.0, "cool", "cushion"),
        ("Powerstay Matte Powder Foundation Warm Sand", 188000.0, "warm", "powder"),
        ("Powerstay Transferproof Matte Lip Cream B01 No.1", 135000.0, "cool", "lip_matte"),
        ("Powerstay Transferproof Matte Lip Cream B10 Warm Coral", 135000.0, "warm", "lip_matte"),
        ("Powerstay Glazed Lock Lip Pigment D04 Skye", 145000.0, "neutral", "lip_gloss"),
        ("Blush On Single 03 Promiscious Peach", 98000.0, "warm", "blush"),
        ("Blush On Single 01 Pink Fantasist", 98000.0, "cool", "blush"),
        ("Powerstay Eye Palette Futurist Gleam", 195000.0, "neutral", "eyeshadow"),
        ("Hyperblack Superstay Liner", 125000.0, "neutral", "eyeliner"),
    ],
    "skintific": [
        ("Cover All Perfect Cushion 01 Vanilla", 159000.0, "cool", "cushion"),
        ("Cover All Perfect Cushion 02 Ivory", 159000.0, "neutral", "cushion"),
        ("Cover All Perfect Cushion 03A Almond", 159000.0, "warm", "cushion"),
        ("Cover All Perfect Cushion 04 Beige", 159000.0, "warm", "cushion"),
        ("All Day Perfect Serum Foundation 02N Natural Ivory", 169000.0, "neutral", "foundation"),
        ("All Day Perfect Serum Foundation 03W Warm Sand", 169000.0, "warm", "foundation"),
        ("Velvet Matte Lip Crayon 01 Peachy Keen", 89000.0, "warm", "lip_matte"),
        ("Velvet Matte Lip Crayon 04 Berry Mauve", 89000.0, "cool", "lip_matte"),
        ("Ultra Cover Compact Powder 02 Ivory", 129000.0, "neutral", "powder"),
        ("5X Ceramide Barrier Moisture Gel", 139000.0, "neutral", "moisturizer"),
    ],
    "maybelline": [
        ("Fit Me Matte + Poreless Liquid Foundation 128 Warm Nude", 149000.0, "warm", "foundation"),
        ("Fit Me Matte + Poreless Liquid Foundation 115 Ivory", 149000.0, "cool", "foundation"),
        ("Superstay Vinyl Ink Liquid Lipstick 15 Peachy", 132000.0, "warm", "lip_gloss"),
        ("Superstay Vinyl Ink Liquid Lipstick 65 Saucy", 132000.0, "cool", "lip_gloss"),
        ("Superstay Matte Ink 117 Groundbreaker Terracotta", 129000.0, "warm", "lip_matte"),
        ("Fit Me Mono Blush 30 Fierce Berry", 95000.0, "cool", "blush"),
        ("Fit Me Mono Blush 40 Proud Coral", 95000.0, "warm", "blush"),
        ("The Blushed Nudes Eyeshadow Palette", 179000.0, "cool", "eyeshadow"),
        ("Hyper Sharp Power Black Eyeliner", 109000.0, "neutral", "eyeliner"),
        ("Lash Sensational Sky High Waterproof Mascara", 139000.0, "neutral", "mascara"),
    ],
    "esqa": [
        ("Flawless Cushion Serum Custard Warm", 165000.0, "warm", "cushion"),
        ("Flawless Cushion Serum Vanilla Cool", 165000.0, "cool", "cushion"),
        ("Flawless Cushion Serum Granola Neutral", 165000.0, "neutral", "cushion"),
        ("Cloud Kiss Refillable Powder Lipstick First Love", 99000.0, "warm", "lip_matte"),
        ("Slick Drip Serum Lip Tint Peachykeen", 89000.0, "warm", "lip_tint"),
        ("Wonder Crush Serum Liquid Blush Honolulu Coral", 85000.0, "warm", "blush"),
        ("Goddess Eyeshadow Palette Peach", 135000.0, "warm", "eyeshadow"),
    ],
    "dear me beauty": [
        ("Airy Poreless Fluid Foundation W01 Golden Ivory", 149000.0, "warm", "foundation"),
        ("Serum Lip Tint Dear Elly Berry", 49000.0, "cool", "lip_tint"),
        ("Hypergloss Lip Balm Dear Rene", 89000.0, "warm", "lip_gloss"),
        ("Baby Facecek Liquid Blush Soft Peony", 79000.0, "neutral", "blush"),
    ],
    "luxcrime": [
        ("2nd Skin Luminous Cushion W01 Warm Honey", 179000.0, "warm", "cushion"),
        ("2nd Skin Luminous Cushion C01 Cool Vanilla", 179000.0, "cool", "cushion"),
        ("Blur & Cover Two Way Cake Buttercream", 129000.0, "warm", "powder"),
        ("Ultra Light Lip Stain Apricot", 89000.0, "warm", "lip_tint"),
    ],
    "blp beauty": [
        ("Cover Cushion W10 Warm Ivory", 189000.0, "warm", "cushion"),
        ("Cover Cushion N15 Medium Ivory", 189000.0, "neutral", "cushion"),
        ("Lip Coat Butter Fudge", 139000.0, "warm", "lip_matte"),
        ("Cheek Stain Peach Melba", 99000.0, "warm", "blush"),
    ],
    "hanasui": [
        ("Serum Cushion SoulMatte 02 Natural", 75000.0, "neutral", "cushion"),
        ("Mattedorable Lip Cream 07 Spark", 32000.0, "warm", "lip_matte"),
        ("Tintdorable Lip Stain 02 Peachy", 25000.0, "warm", "lip_tint"),
    ],
    "implora": [
        ("Healthy Glow Cushion 03 Warm Beige", 68000.0, "warm", "cushion"),
        ("Urban Lip Cream Matte 02 Terra Cotta", 24000.0, "warm", "lip_matte"),
        ("Jelly Tint 06 Flamingo Peach", 23000.0, "warm", "lip_tint"),
    ],
}


@app.post("/api/v1/admin/products/scrape")
async def fetch_products(req: ScrapeRequest):
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)

    brand_query = req.brand.strip().lower()
    display_brand = req.brand.strip().title() if req.brand.strip() else "Semua Brand"
    products_added = 0
    products_updated = 0

    try:
        if brand_query in ["", "all", "semua", "100", "100+", "mega", "katalog", "full"]:
            for b_key, catalog_items in EXTENDED_CATALOGS.items():
                b_title = "Instaperfect" if b_key == "instaperfect" else b_key.title()
                for p_name, p_price, p_tone, p_cat in catalog_items:
                    full_name = f"{b_title} {p_name}" if not p_name.lower().startswith(b_key) else p_name
                    p_img = CATEGORY_IMAGES.get(p_cat, get_accurate_product_image(full_name))

                    cursor.execute("SELECT product_id FROM makeup_products WHERE name = %s", (full_name,))
                    existing = cursor.fetchone()
                    if not existing:
                        cursor.execute(
                            "INSERT INTO makeup_products (name, brand, price, target_undertone, image_url) VALUES (%s, %s, %s, %s, %s)",
                            (full_name, b_title, p_price, p_tone, p_img)
                        )
                        products_added += 1
                    else:
                        cursor.execute(
                            "UPDATE makeup_products SET image_url = %s, target_undertone = %s, price = %s WHERE product_id = %s",
                            (p_img, p_tone, p_price, existing['product_id'])
                        )
                        products_updated += 1

            conn.commit()
            cursor.close()
            conn.close()
            return {
                "success": True,
                "message": f"Mega Scrape Berhasil! {products_added} produk baru ditambahkan & {products_updated} diperbarui (Termasuk Instaperfect Cushion & Brand Populer)."
            }

        matched_keys = [k for k in EXTENDED_CATALOGS.keys() if k in brand_query or brand_query in k]

        if matched_keys:
            for matched_key in matched_keys:
                b_title = "Instaperfect" if matched_key == "instaperfect" else matched_key.title()
                for p_name, p_price, p_tone, p_cat in EXTENDED_CATALOGS[matched_key]:
                    full_name = f"{b_title} {p_name}" if not p_name.lower().startswith(matched_key) else p_name
                    p_img = CATEGORY_IMAGES.get(p_cat, get_accurate_product_image(full_name))

                    cursor.execute("SELECT product_id FROM makeup_products WHERE name = %s", (full_name,))
                    existing = cursor.fetchone()
                    if not existing:
                        cursor.execute(
                            "INSERT INTO makeup_products (name, brand, price, target_undertone, image_url) VALUES (%s, %s, %s, %s, %s)",
                            (full_name, b_title, p_price, p_tone, p_img)
                        )
                        products_added += 1
                    else:
                        cursor.execute(
                            "UPDATE makeup_products SET image_url = %s, target_undertone = %s, price = %s WHERE product_id = %s",
                            (p_img, p_tone, p_price, existing['product_id'])
                        )
                        products_updated += 1

        try:
            api_url = f"http://makeup-api.herokuapp.com/api/v1/products.json?brand={brand_query}"
            response = requests.get(api_url, timeout=12)

            if response.status_code == 200 and isinstance(response.json(), list) and len(response.json()) > 0:
                data = response.json()
                for idx, item in enumerate(data[:120]):
                    name = (item.get('name') or '').strip()
                    if not name:
                        continue
                    product_type = item.get('product_type') or ''
                    price_usd = float(item.get('price') or 0.0)
                    if price_usd <= 0:
                        price_usd = 11.5
                    price_idr = round(price_usd * 15500.0, -2)

                    raw_img = (item.get('api_featured_image') or item.get('image_link') or '').strip()
                    if raw_img.startswith('//'):
                        raw_img = "https:" + raw_img
                    elif raw_img.startswith('http://'):
                        raw_img = raw_img.replace('http://', 'https://', 1)

                    if not raw_img or any(dead in raw_img for dead in ['purpicks', 'imancosmetics', 'sallybs']):
                        image_url = get_accurate_product_image(name, product_type)
                    else:
                        image_url = raw_img

                    colors = item.get('product_colors') or []
                    shade_names = " ".join([c.get('colour_name', '') for c in colors[:3] if c.get('colour_name')])
                    smart_undertone = determine_undertone(f"{name} {shade_names}", idx)

                    cursor.execute("SELECT product_id FROM makeup_products WHERE name = %s", (name,))
                    existing = cursor.fetchone()
                    if not existing:
                        cursor.execute(
                            "INSERT INTO makeup_products (name, brand, price, target_undertone, image_url) VALUES (%s, %s, %s, %s, %s)",
                            (name, display_brand, price_idr, smart_undertone, image_url)
                        )
                        products_added += 1
                    else:
                        cursor.execute(
                            "UPDATE makeup_products SET image_url = %s, target_undertone = %s WHERE product_id = %s",
                            (image_url, smart_undertone, existing['product_id'])
                        )
                        products_updated += 1
        except Exception as api_err:
            print(f"Makeup API Notice: {api_err}")

        if products_added == 0 and products_updated == 0:
            generated_catalog = [
                (f"{display_brand} Skincover Air Cushion W11 Warm Ivory", 179000.0, "warm", "cushion"),
                (f"{display_brand} Skincover Air Cushion C12 Cool Ivory", 179000.0, "cool", "cushion"),
                (f"{display_brand} Skincover Air Cushion N21 Neutral Beige", 179000.0, "neutral", "cushion"),
                (f"{display_brand} Velvet Matte Lip Cream Peach Terracotta", 59000.0, "warm", "lip_matte"),
                (f"{display_brand} Velvet Matte Lip Cream Mauve Berry", 59000.0, "cool", "lip_matte"),
                (f"{display_brand} Soft Blur Compact Powder Warm Beige", 65000.0, "warm", "powder"),
            ]
            for p_name, p_price, p_tone, p_cat in generated_catalog:
                p_img = CATEGORY_IMAGES[p_cat]
                cursor.execute("SELECT product_id FROM makeup_products WHERE name = %s", (p_name,))
                if not cursor.fetchone():
                    cursor.execute(
                        "INSERT INTO makeup_products (name, brand, price, target_undertone, image_url) VALUES (%s, %s, %s, %s, %s)",
                        (p_name, display_brand, p_price, p_tone, p_img)
                    )
                    products_added += 1

        conn.commit()
        cursor.close()
        conn.close()
        return {
            "success": True,
            "message": f"Berhasil! {products_added} produk baru ditambahkan & {products_updated} diperbarui untuk {display_brand}."
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": f"Kesalahan sistem: {str(e)}"})


# =====================================================================
# ENDPOINT ANALISIS WAJAH & REKOMENDASI
# =====================================================================
@app.post("/api/v1/analyze/undertone")
async def analyze_undertone(
    request: Request,
    image: UploadFile = File(...),
    user_id: str = Form("usr_dummy_01"),
    detected_undertone: str | None = Form(None)
):
    try:
        safe_name = os.path.basename(image.filename or "face.jpg").replace(" ", "_")
        file_name = f"{int(time.time() * 1000)}_{safe_name}"
        disk_path = os.path.join(UPLOADS_DIR, file_name)
        rel_path = f"uploads/{file_name}"

        file_bytes = await image.read()
        with open(disk_path, "wb") as buffer:
            buffer.write(file_bytes)

        final_undertone = detected_undertone.strip().lower() if detected_undertone else None

        if not final_undertone or final_undertone not in ['warm', 'cool', 'neutral']:
            try:
                vlm_res = requests.post(
                    VLM_PREDICT_URL,
                    files={"file": (safe_name, file_bytes, image.content_type or "image/jpeg")},
                    timeout=25
                )
                if vlm_res.status_code == 200:
                    vlm_json = vlm_res.json()
                    final_undertone = (vlm_json.get("pred_class") or "neutral").strip().lower()
                else:
                    final_undertone = "neutral"
            except Exception as vlm_err:
                print(f"VLM API Notice: {vlm_err}")
                final_undertone = "neutral"

        conn = get_db_connection()
        cursor = conn.cursor()

        cursor.execute("SELECT uid FROM users WHERE uid = %s", (user_id,))
        if not cursor.fetchone():
            cursor.execute(
                "INSERT INTO users (uid, email, name, role) VALUES (%s, %s, %s, %s)",
                (user_id, f"{user_id}@tonematch.app", "Pengguna ToneMatch", "user")
            )
            conn.commit()

        history_id = f"hist_{int(time.time() * 1000)}"
        cursor.execute(
            "INSERT INTO classification_histories (history_id, user_id, image_url, detected_undertone, confidence_score) VALUES (%s, %s, %s, %s, %s)",
            (history_id, user_id, rel_path, final_undertone, 0.96)
        )
        conn.commit()
        cursor.close()
        conn.close()

        full_url = build_full_media_url(rel_path, request)
        return {
            "success": True,
            "message": f"Terdeteksi Undertone: {final_undertone.upper()}",
            "data": {
                "history_id": history_id,
                "undertone": final_undertone,
                "image_url": rel_path,
                "full_image_url": full_url,
            }
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.put("/api/v1/history/{history_id}/undertone")
async def update_history_undertone(history_id: str, request: Request):
    try:
        data = await request.json()
        new_tone = (data.get("undertone") or "neutral").strip().lower()
        if new_tone not in ["warm", "cool", "neutral"]:
            return JSONResponse(status_code=400, content={"success": False, "error": "Undertone tidak valid"})
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("UPDATE classification_histories SET detected_undertone = %s WHERE history_id = %s", (new_tone, history_id))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": f"Undertone diperbarui menjadi {new_tone.upper()}"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/recommendations/{undertone}")
def get_recommendations(undertone: str, user_id: str = "usr_dummy_01"):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT p.product_id, p.name AS product_name, p.price, p.brand, p.image_url, p.target_undertone AS undertone,
                   CASE WHEN f.favorite_id IS NOT NULL THEN 1 ELSE 0 END AS is_saved
            FROM makeup_products p
            LEFT JOIN favorite_products f ON p.product_id = f.product_id AND f.user_id = %s
            WHERE p.target_undertone = %s
            ORDER BY p.product_id DESC
            LIMIT 120
        """, (user_id, undertone.lower()))
        products = cursor.fetchall()
        for p in products:
            if p.get('price') is not None:
                p['price'] = float(p['price'])
            p['is_saved'] = bool(p['is_saved'])
        cursor.close()
        conn.close()
        return {"success": True, "data": products}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/products")
def get_all_products():
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT product_id, name AS product_name, brand, price, target_undertone AS undertone, image_url FROM makeup_products ORDER BY product_id DESC")
        products = cursor.fetchall()
        for p in products:
            if p.get('price') is not None:
                p['price'] = float(p['price'])
        cursor.close()
        conn.close()
        return {"success": True, "data": products}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/admin/products")
async def add_product(data: ProductCreate):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        img_url = data.image_url.strip() if data.image_url and data.image_url.strip() != "" else get_accurate_product_image(data.product_name)
        cursor.execute(
            "INSERT INTO makeup_products (name, brand, price, target_undertone, image_url) VALUES (%s, %s, %s, %s, %s)",
            (data.product_name, data.brand, data.price, data.undertone, img_url)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Produk berhasil ditambahkan!"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.put("/api/v1/admin/products/{product_id}")
async def update_product(product_id: int, data: ProductCreate):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        img_url = data.image_url.strip() if data.image_url and data.image_url.strip() != "" else get_accurate_product_image(data.product_name)
        cursor.execute(
            "UPDATE makeup_products SET name = %s, brand = %s, price = %s, target_undertone = %s, image_url = %s WHERE product_id = %s",
            (data.product_name, data.brand, data.price, data.undertone, img_url, product_id)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Produk berhasil diperbarui!"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/admin/products/{product_id}")
def delete_product(product_id: int):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("DELETE FROM makeup_products WHERE product_id = %s", (product_id,))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Produk berhasil dihapus"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/history/{user_id}")
def get_history(user_id: str, request: Request):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute(
            "SELECT history_id, detected_undertone, confidence_score, created_at, image_url FROM classification_histories WHERE user_id = %s ORDER BY created_at DESC",
            (user_id,)
        )
        histories = cursor.fetchall()
        for item in histories:
            if isinstance(item['created_at'], datetime):
                item['created_at'] = item['created_at'].isoformat()
            rel = normalize_relative_media_path(item.get('image_url'))
            item['image_url'] = rel
            item['full_image_url'] = build_full_media_url(rel, request)
        cursor.close()
        conn.close()
        return {"success": True, "data": histories}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/history/{history_id}")
def delete_history(history_id: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("SELECT image_url FROM classification_histories WHERE history_id = %s", (history_id,))
        row = cursor.fetchone()
        if row and row[0]:
            rel = normalize_relative_media_path(row[0])
            if rel and rel.startswith("uploads/"):
                disk_path = os.path.join(BASE_DIR, rel)
                if os.path.exists(disk_path):
                    os.remove(disk_path)
        cursor.execute("DELETE FROM classification_histories WHERE history_id = %s", (history_id,))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Riwayat dihapus"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/favorites/{user_id}")
def get_favorites(user_id: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("""
            SELECT f.favorite_id, p.product_id, p.name AS product_name, p.price, p.brand AS brand_name, p.image_url 
            FROM favorite_products f
            JOIN makeup_products p ON f.product_id = p.product_id
            WHERE f.user_id = %s
        """, (user_id,))
        favorites = cursor.fetchall()
        for f in favorites:
            if f.get('price') is not None:
                f['price'] = float(f['price'])
        cursor.close()
        conn.close()
        return {"success": True, "data": favorites}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/favorites")
async def add_favorite(request: Request):
    try:
        data = await request.json()
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("INSERT INTO favorite_products (favorite_id, user_id, product_id) VALUES (%s, %s, %s)", (f"fav_{int(time.time())}", data.get("user_id"), data.get("product_id")))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Disimpan ke favorit!"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/favorites/{user_id}/{product_id}")
def delete_favorite_by_product(user_id: str, product_id: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("DELETE FROM favorite_products WHERE user_id = %s AND product_id = %s", (user_id, product_id))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Dihapus dari favorit"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/favorites/{favorite_id}")
def delete_favorite(favorite_id: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("DELETE FROM favorite_products WHERE favorite_id = %s", (favorite_id,))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Dihapus dari favorit"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/users/{user_id}")
def get_user_profile(user_id: str, request: Request):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT uid, email, name, role, avatar_url, two_factor_enabled FROM users WHERE uid = %s", (user_id,))
        user = cursor.fetchone()
        if not user:
            cursor.execute("INSERT INTO users (uid, email, name, role) VALUES (%s, %s, %s, %s)", (user_id, 'test@tonematch.app', 'Alvito Aryo', 'super_admin' if user_id == 'usr_dummy_01' else 'user'))
            conn.commit()
            cursor.execute("SELECT uid, email, name, role, avatar_url, two_factor_enabled FROM users WHERE uid = %s", (user_id,))
            user = cursor.fetchone()
        if user:
            rel = normalize_relative_media_path(user.get('avatar_url'))
            user['avatar_url'] = rel
            user['full_avatar_url'] = build_full_media_url(rel, request)
            user['two_factor_enabled'] = bool(user.get('two_factor_enabled'))
        cursor.close()
        conn.close()
        return {"success": True, "data": user}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.put("/api/v1/users/{user_id}")
def update_user_profile(
    request: Request,
    user_id: str,
    name: str = Form(None),
    email: str = Form(None),
    role: str = Form(None),
    remove_avatar: str = Form("false"),
    avatar: UploadFile | None = File(None)
):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT * FROM users WHERE uid = %s", (user_id,))
        user = cursor.fetchone()
        avatar_path = normalize_relative_media_path(user.get('avatar_url')) if user else None

        if remove_avatar == "true":
            avatar_path = None
        elif avatar and avatar.filename:
            safe_avatar = os.path.basename(avatar.filename).replace(" ", "_")
            file_name = f"avatar_{user_id}_{int(time.time())}_{safe_avatar}"
            disk_path = os.path.join(UPLOADS_DIR, file_name)
            with open(disk_path, "wb") as buffer:
                buffer.write(avatar.file.read())
            avatar_path = f"uploads/{file_name}"

        new_name = name if name is not None and name.strip() != "" else ("Alvito Aryo" if not user else user['name'])
        new_email = email if email is not None and email.strip() != "" else ("test@tonematch.app" if not user else user['email'])
        new_role = role if role is not None and role.strip() != "" else ("super_admin" if not user else user.get('role', 'user'))

        if not user:
            cursor.execute("INSERT INTO users (uid, email, name, role, avatar_url) VALUES (%s, %s, %s, %s, %s)", (user_id, new_email, new_name, new_role, avatar_path))
        else:
            cursor.execute("UPDATE users SET name = %s, email = %s, role = %s, avatar_url = %s WHERE uid = %s", (new_name, new_email, new_role, avatar_path, user_id))
            cursor.execute("UPDATE community_posts SET author_name = %s WHERE user_uid = %s", (new_name, user_id))

        conn.commit()
        cursor.close()
        conn.close()
        full_avatar = build_full_media_url(avatar_path, request)
        return {
            "success": True,
            "message": "Profil diperbarui!",
            "avatar_url": avatar_path,
            "full_avatar_url": full_avatar,
            "role": new_role
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/users/{user_id}")
async def delete_self_account(user_id: str, request: Request):
    try:
        body = {}
        try:
            body = await request.json()
        except Exception:
            body = {}

        password_input = (body.get("password") or "").strip()

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT uid, password, avatar_url FROM users WHERE uid = %s", (user_id,))
        user = cursor.fetchone()

        if not user:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Akun tidak ditemukan."})

        if password_input and user.get("password"):
            if user["password"] != hash_password(password_input):
                cursor.close()
                conn.close()
                return JSONResponse(status_code=401, content={"success": False, "error": "Password salah! Akun batal dihapus."})

        if user.get("avatar_url"):
            rel = normalize_relative_media_path(user["avatar_url"])
            if rel and rel.startswith("uploads/"):
                disk_path = os.path.join(BASE_DIR, rel)
                if os.path.exists(disk_path):
                    try:
                        os.remove(disk_path)
                    except Exception:
                        pass

        cursor.execute("DELETE FROM community_posts WHERE user_uid = %s", (user_id,))
        cursor.execute("DELETE FROM favorite_products WHERE user_id = %s", (user_id,))
        cursor.execute("DELETE FROM classification_histories WHERE user_id = %s", (user_id,))
        cursor.execute("DELETE FROM users WHERE uid = %s", (user_id,))
        conn.commit()
        cursor.close()
        conn.close()

        return {"success": True, "message": "Akun beserta seluruh data Anda berhasil dihapus secara permanen."}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


# =====================================================================
# ENDPOINT MAKEUP COMMUNITY, KOMENTAR & PENYIMPANAN PRESET
# =====================================================================
def _parse_json_list(raw_val):
    if not raw_val:
        return []
    if isinstance(raw_val, list):
        return raw_val
    try:
        parsed = json.loads(raw_val)
        return parsed if isinstance(parsed, list) else []
    except Exception:
        return []


def _format_community_post_row(
    row: dict,
    user_uid: str | None = None,
    user_avatars: dict | None = None,
    request: Request | None = None
) -> dict:
    liked_by = _parse_json_list(row.get("liked_by_json"))
    saved_by = _parse_json_list(row.get("saved_by_json"))
    items = _parse_json_list(row.get("items_json"))
    comments = _parse_json_list(row.get("comments_json"))

    if user_avatars:
        for cmt in comments:
            if isinstance(cmt, dict):
                c_uid = cmt.get("user_uid", "")
                if c_uid in user_avatars and user_avatars[c_uid]:
                    cmt["author_photo_url"] = user_avatars[c_uid]

    is_liked = bool(user_uid and user_uid in liked_by)
    is_saved = bool(user_uid and user_uid in saved_by)

    created_str = (
        row["created_at"].isoformat()
        if isinstance(row.get("created_at"), datetime)
        else str(row.get("created_at") or "")
    )

    owner_uid = row.get("user_uid", "")
    raw_avatar = row.get("author_avatar_url") or (user_avatars.get(owner_uid) if user_avatars else None)
    author_avatar_rel = normalize_relative_media_path(raw_avatar)
    report_image_rel = normalize_relative_media_path(row.get("image_url"))

    return {
        "post_id": row["post_id"],
        "user_uid": owner_uid,
        "author_name": row.get("author_name") or "Pengguna ToneMatch",
        "author_avatar_url": author_avatar_rel,
        "author_photo_url": author_avatar_rel,
        "post_type": row["post_type"],
        "undertone": row["undertone"],
        "title": row["title"],
        "description": row["description"] or "",
        "items": items,
        "opacity": float(row["opacity"]) if row.get("opacity") is not None else 0.80,
        "image_url": report_image_rel,
        "full_image_url": build_full_media_url(report_image_rel, request),
        "likes_count": int(row.get("likes_count") or len(liked_by)),
        "is_liked": is_liked,
        "is_saved": is_saved,
        "comments": comments,
        "comments_count": len(comments),
        "created_at": created_str,
    }


@app.get("/api/v1/community/posts")
def get_community_posts(
    request: Request,
    post_type: str | None = None,
    undertone: str | None = None,
    user_uid: str | None = None,
    saved_only: bool = False
):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT uid, avatar_url FROM users")
        user_avatars = {
            str(u["uid"]): normalize_relative_media_path(u.get("avatar_url"))
            for u in cursor.fetchall()
            if u.get("avatar_url")
        }

        query = "SELECT * FROM community_posts WHERE 1=1"
        params = []

        if post_type and post_type.strip().lower() not in ["", "all", "semua"]:
            query += " AND LOWER(post_type) = %s"
            params.append(post_type.strip().lower())

        if undertone and undertone.strip().lower() not in ["", "all", "semua"]:
            tone_upper = undertone.strip().upper()
            query += " AND (UPPER(undertone) = %s OR UPPER(undertone) LIKE '%%ALL%%' OR UPPER(undertone) LIKE '%%FREE%%')"
            params.append(tone_upper)

        query += " ORDER BY created_at DESC"
        cursor.execute(query, tuple(params))
        rows = cursor.fetchall()

        results = []
        for row in rows:
            formatted = _format_community_post_row(
                row, user_uid=user_uid, user_avatars=user_avatars, request=request
            )
            if saved_only and not formatted["is_saved"]:
                continue
            results.append(formatted)

        cursor.close()
        conn.close()
        return {"success": True, "data": results}
    except Exception as e:
        print(f"Error get_community_posts: {e}")
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/community/posts/{post_id}")
def get_community_post_detail(post_id: str, request: Request, user_uid: str | None = None):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        cursor.execute("SELECT uid, avatar_url FROM users")
        user_avatars = {
            str(u["uid"]): normalize_relative_media_path(u.get("avatar_url"))
            for u in cursor.fetchall()
            if u.get("avatar_url")
        }

        cursor.execute("SELECT * FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        cursor.close()
        conn.close()

        if not row:
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        return {
            "success": True,
            "data": _format_community_post_row(
                row, user_uid=user_uid, user_avatars=user_avatars, request=request
            )
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/community/posts")
async def create_community_post(request: Request):
    try:
        data = await request.json()
        post_id = f"post_{int(time.time() * 1000)}"
        user_uid = (data.get("user_uid") or data.get("user_id") or "usr_dummy_01").strip()
        author_name = (data.get("author_name") or "Pengguna ToneMatch").strip()
        post_type = (data.get("post_type") or "report_card").strip().lower()
        undertone = (data.get("undertone") or "NEUTRAL").strip().upper()
        title = (data.get("title") or "Makeup Look").strip()
        description = (data.get("description") or "").strip()
        items = data.get("items") if isinstance(data.get("items"), list) else []
        opacity = float(data.get("opacity") or 0.80)

        image_rel = normalize_relative_media_path(data.get("image_url"))
        image_base64 = (
            data.get("image_base64")
            or data.get("snapshot_base64")
            or data.get("photo_base64")
            or data.get("image")
        )
        if image_base64 and isinstance(image_base64, str) and image_base64.strip() != "":
            try:
                b64_clean = image_base64.split(",")[-1].strip()
                img_bytes = base64.b64decode(b64_clean)
                img_pil = Image.open(io.BytesIO(img_bytes)).convert("RGB")
                img_pil.thumbnail((960, 960))
                disk_path = os.path.join(COMMUNITY_UPLOADS_DIR, f"{post_id}.jpg")
                img_pil.save(disk_path, format="JPEG", quality=85, optimize=True)
                image_rel = f"uploads/community/{post_id}.jpg"
            except Exception as img_err:
                print(f"Community image decode notice: {img_err}")

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)

        _ensure_column(cursor, "community_posts", "saved_by_json", "LONGTEXT")
        _ensure_column(cursor, "community_posts", "comments_json", "LONGTEXT")

        cursor.execute("SELECT avatar_url FROM users WHERE uid = %s", (user_uid,))
        u_row = cursor.fetchone()
        author_avatar_rel = normalize_relative_media_path(u_row.get("avatar_url")) if u_row else None

        cursor.execute(
            """
            INSERT INTO community_posts
            (post_id, user_uid, author_name, post_type, undertone, title, description, items_json, opacity, image_url, likes_count, liked_by_json, saved_by_json, comments_json)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 0, '[]', '[]', '[]')
            """,
            (
                post_id,
                user_uid,
                author_name,
                post_type,
                undertone,
                title,
                description,
                json.dumps(items),
                opacity,
                image_rel,
            )
        )
        conn.commit()
        cursor.close()
        conn.close()

        return {
            "success": True,
            "message": "Berhasil dipublikasikan ke Makeup Community!",
            "data": {
                "post_id": post_id,
                "user_uid": user_uid,
                "author_name": author_name,
                "author_avatar_url": author_avatar_rel,
                "author_photo_url": author_avatar_rel,
                "post_type": post_type,
                "undertone": undertone,
                "title": title,
                "description": description,
                "items": items,
                "opacity": opacity,
                "image_url": image_rel,
                "full_image_url": build_full_media_url(image_rel, request),
                "likes_count": 0,
                "is_liked": False,
                "is_saved": False,
                "comments": [],
                "comments_count": 0,
                "created_at": datetime.utcnow().isoformat() + "Z",
            }
        }
    except Exception as e:
        print(f"Error create_community_post: {e}")
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/community/posts/{post_id}/like")
async def toggle_like_community_post(post_id: str, request: Request):
    try:
        data = await request.json()
        user_uid = (data.get("user_uid") or data.get("user_id") or "").strip()
        if not user_uid:
            return JSONResponse(status_code=400, content={"success": False, "error": "user_uid wajib diisi"})

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT liked_by_json FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        if not row:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        liked_by = _parse_json_list(row.get("liked_by_json"))
        if user_uid in liked_by:
            liked_by.remove(user_uid)
            is_liked = False
        else:
            liked_by.append(user_uid)
            is_liked = True

        likes_count = len(liked_by)
        cursor.execute(
            "UPDATE community_posts SET liked_by_json = %s, likes_count = %s WHERE post_id = %s",
            (json.dumps(liked_by), likes_count, post_id)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "is_liked": is_liked, "likes_count": likes_count}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/community/posts/{post_id}/save")
async def toggle_save_community_post(post_id: str, request: Request):
    try:
        data = await request.json()
        user_uid = (data.get("user_uid") or data.get("user_id") or "").strip()
        if not user_uid:
            return JSONResponse(status_code=400, content={"success": False, "error": "user_uid wajib diisi"})

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT saved_by_json FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        if not row:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        saved_by = _parse_json_list(row.get("saved_by_json"))
        if user_uid in saved_by:
            saved_by.remove(user_uid)
            is_saved = False
        else:
            saved_by.append(user_uid)
            is_saved = True

        cursor.execute(
            "UPDATE community_posts SET saved_by_json = %s WHERE post_id = %s",
            (json.dumps(saved_by), post_id)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "is_saved": is_saved}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.post("/api/v1/community/posts/{post_id}/comments")
async def add_community_comment(post_id: str, request: Request):
    try:
        data = await request.json()
        user_uid = (data.get("user_uid") or data.get("user_id") or "usr_dummy_01").strip()
        author_name = (data.get("author_name") or "Pengguna ToneMatch").strip()
        text = (data.get("text") or data.get("comment") or "").strip()
        if not text:
            return JSONResponse(status_code=400, content={"success": False, "error": "Komentar tidak boleh kosong"})

        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT comments_json FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        if not row:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        cursor.execute("SELECT avatar_url FROM users WHERE uid = %s", (user_uid,))
        u_row = cursor.fetchone()
        author_avatar_rel = normalize_relative_media_path(u_row.get("avatar_url")) if u_row else None

        comments = _parse_json_list(row.get("comments_json"))
        comment_obj = {
            "comment_id": f"cmt_{int(time.time() * 1000)}",
            "user_uid": user_uid,
            "author_name": author_name,
            "author_photo_url": author_avatar_rel,
            "text": text,
            "created_at": data.get("created_at") or (datetime.utcnow().isoformat() + "Z"),
        }
        comments.append(comment_obj)

        cursor.execute(
            "UPDATE community_posts SET comments_json = %s WHERE post_id = %s",
            (json.dumps(comments), post_id)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "data": comments}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/community/posts/{post_id}/comments/{comment_id}")
def delete_community_comment(post_id: str, comment_id: str, user_uid: str | None = None):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT comments_json FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        if not row:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        comments = _parse_json_list(row.get("comments_json"))
        filtered_comments = [
            c for c in comments
            if str(c.get("comment_id") or c.get("id") or "") != comment_id
        ]

        cursor.execute(
            "UPDATE community_posts SET comments_json = %s WHERE post_id = %s",
            (json.dumps(filtered_comments), post_id)
        )
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "data": filtered_comments}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/community/posts/{post_id}")
def delete_community_post(post_id: str, user_uid: str | None = None):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT user_uid, image_url FROM community_posts WHERE post_id = %s", (post_id,))
        row = cursor.fetchone()
        if not row:
            cursor.close()
            conn.close()
            return JSONResponse(status_code=404, content={"success": False, "error": "Postingan tidak ditemukan"})

        if row.get("image_url"):
            rel = normalize_relative_media_path(row["image_url"])
            if rel and rel.startswith("uploads/"):
                disk_path = os.path.join(BASE_DIR, rel)
                if os.path.exists(disk_path):
                    try:
                        os.remove(disk_path)
                    except Exception:
                        pass

        cursor.execute("DELETE FROM community_posts WHERE post_id = %s", (post_id,))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Postingan berhasil dihapus"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


# =====================================================================
# ENDPOINT SUPER ADMIN DASHBOARD
# =====================================================================
@app.get("/api/v1/admin/stats")
def get_admin_stats():
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT COUNT(*) AS total_users FROM users")
        users_count = cursor.fetchone()['total_users']
        cursor.execute("SELECT COUNT(*) AS total_history FROM classification_histories")
        history_count = cursor.fetchone()['total_history']
        cursor.execute("SELECT COUNT(*) AS total_products FROM makeup_products")
        products_count = cursor.fetchone()['total_products']
        cursor.execute("SELECT COUNT(*) AS total_posts FROM community_posts")
        posts_count = cursor.fetchone()['total_posts']
        cursor.close()
        conn.close()
        return {
            "success": True,
            "data": {
                "total_users": users_count,
                "total_history": history_count,
                "total_scans": history_count,
                "total_products": products_count,
                "total_posts": posts_count,
                "total_community_posts": posts_count,
            }
        }
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.get("/api/v1/admin/users")
def get_all_users(request: Request):
    try:
        conn = get_db_connection()
        cursor = conn.cursor(dictionary=True)
        cursor.execute("SELECT uid, name, email, role, avatar_url, created_at FROM users ORDER BY created_at DESC")
        users = cursor.fetchall()
        for u in users:
            if isinstance(u.get('created_at'), datetime):
                u['created_at'] = u['created_at'].isoformat()
            rel = normalize_relative_media_path(u.get('avatar_url'))
            u['avatar_url'] = rel
            u['full_avatar_url'] = build_full_media_url(rel, request)
        cursor.close()
        conn.close()
        return {"success": True, "data": users}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.put("/api/v1/admin/users/{target_uid}/role")
@app.post("/api/v1/admin/users/{target_uid}/role")
async def update_user_role(target_uid: str, request: Request):
    try:
        data = await request.json()
        new_role = data.get("role")
        if new_role not in ['super_admin', 'admin', 'user']:
            return JSONResponse(status_code=400, content={"success": False, "error": "Role tidak valid"})
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("UPDATE users SET role = %s WHERE uid = %s", (new_role, target_uid))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": f"Role berhasil diubah menjadi {new_role.upper()}!"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})


@app.delete("/api/v1/admin/users/{target_uid}")
def delete_user(target_uid: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute("DELETE FROM community_posts WHERE user_uid = %s", (target_uid,))
        cursor.execute("DELETE FROM favorite_products WHERE user_id = %s", (target_uid,))
        cursor.execute("DELETE FROM classification_histories WHERE user_id = %s", (target_uid,))
        cursor.execute("DELETE FROM users WHERE uid = %s", (target_uid,))
        conn.commit()
        cursor.close()
        conn.close()
        return {"success": True, "message": "Akun pengguna beserta seluruh datanya berhasil dihapus!"}
    except Exception as e:
        return JSONResponse(status_code=500, content={"success": False, "error": str(e)})