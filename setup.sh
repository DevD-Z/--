#!/bin/bash
set -e

# ==========================================
#  Hotdog. Tool - Termux 1-Command Setup
# ==========================================
REPO_RAW="https://raw.githubusercontent.com/DevD-Z/--/main"
MAIN_URL="${MAIN_URL:-$REPO_RAW/main}"
APK_URL="${APK_URL:-$REPO_RAW/HotdogControl.apk}"

INSTALL_DIR="$HOME/hotdog"
BIN_PATH="$INSTALL_DIR/main"
SHORTCUT_PATH="$PREFIX/bin/hotdog"
APK_DST="/sdcard/Download/HotdogControl.apk"
NO_RUN=0

for arg in "$@"; do
    case "$arg" in
        --no-run) NO_RUN=1 ;;
    esac
done

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
fi

echo -e "\033[1;36m==========================================\033[0m"
echo -e "\033[1;33m   Hotdog. Tool - Auto Setup & Run\033[0m"
echo -e "\033[1;36m==========================================\033[0m"

# 1. ตรวจสอบสถาปัตยกรรม CPU
ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
case "$ARCH" in
    aarch64|arm64)
        echo -e "\033[1;32m[+] CPU Architecture: $ARCH (Supported)\033[0m"
        ;;
    *)
        echo -e "\033[1;31m[-] ไม่รองรับสถาปัตยกรรมนี้: $ARCH (รองรับเฉพาะ aarch64 / arm64)\033[0m"
        exit 1
        ;;
esac

# 2. ขอสิทธิ์ Storage (ถ้ายังไม่ได้ตั้งค่า)
if [ ! -d "$HOME/storage" ]; then
    echo -e "\033[1;34m[+] กำลังขอสิทธิ์เข้าถึง Storage... (กด Allow บนหน้าจอ)\033[0m"
    termux-setup-storage || true
    sleep 2
fi

# 3. ตรวจสอบ curl
if ! command -v curl >/dev/null 2>&1; then
    echo -e "\033[1;34m[+] กำลังติดตั้ง curl...\033[0m"
    pkg update -y && pkg install -y curl
fi

# 4. เปิดสิทธิ์ allow-external-apps สำหรับ HotdogControl APK (Direct CLI)
mkdir -p "$HOME/.termux"
TERMUX_PROPS="$HOME/.termux/termux.properties"
if ! grep -Eq '^\s*allow-external-apps\s*=\s*true' "$TERMUX_PROPS" 2>/dev/null; then
    echo "allow-external-apps = true" >> "$TERMUX_PROPS"
    command -v termux-reload-settings >/dev/null 2>&1 && termux-reload-settings || true
    echo -e "\033[1;32m[+] เปิด allow-external-apps = true สำหรับแอป HotdogControl แล้ว\033[0m"
fi

# 5. เตรียมโฟลเดอร์ติดตั้ง
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# 6. ดาวน์โหลดไฟล์ main (หรือดึงจากโฟลเดอร์เดียวกัน / Download)
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/main" ] && [ "$SCRIPT_DIR" != "$INSTALL_DIR" ]; then
    echo -e "\033[1;34m[+] พบไฟล์ main ในโฟลเดอร์เดียวกัน กำลังติดตั้ง...\033[0m"
    cp "$SCRIPT_DIR/main" "$BIN_PATH"
elif curl -fsSL "$MAIN_URL" -o "$BIN_PATH.tmp"; then
    mv "$BIN_PATH.tmp" "$BIN_PATH"
    echo -e "\033[1;32m[+] ดาวน์โหลด main เวอร์ชันล่าสุดสำเร็จ\033[0m"
elif [ -f "/sdcard/Download/main" ]; then
    echo -e "\033[1;34m[+] พบไฟล์ใน /sdcard/Download/main กำลังคัดลอก...\033[0m"
    cp "/sdcard/Download/main" "$BIN_PATH"
elif [ -f "$BIN_PATH" ]; then
    echo -e "\033[1;32m[+] พบไฟล์โปรแกรมอยู่แล้วใน $BIN_PATH\033[0m"
else
    echo -e "\033[1;31m[-] ดาวน์โหลด main ไม่สำเร็จ ($MAIN_URL)\033[0m"
    exit 1
fi

# 7. ตรวจสอบความสมบูรณ์ของไฟล์ ELF Binary
MAGIC=$(head -c 4 "$BIN_PATH" | od -An -tx1 | tr -d ' \n')
if [ "$MAGIC" != "7f454c46" ]; then
    echo -e "\033[1;31m[-] ไฟล์ main ไม่สมบูรณ์หรือไม่ใช่ ELF Binary\033[0m"
    rm -f "$BIN_PATH"
    exit 1
fi

# 8. ให้สิทธิ์รัน + สร้างคำสั่งลัด $PREFIX/bin/hotdog (รองรับทั้ง Terminal และ Direct CLI RUN_COMMAND)
chmod 755 "$BIN_PATH"

cat > "$SHORTCUT_PATH" << 'EOF'
#!/data/data/com.termux/files/usr/bin/bash
export PREFIX="/data/data/com.termux/files/usr"
export HOME="/data/data/com.termux/files/home"
export PATH="$PREFIX/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export TMPDIR="${TMPDIR:-$PREFIX/tmp}"
mkdir -p "$TMPDIR" 2>/dev/null || true
cd "$HOME/hotdog" && exec "$HOME/hotdog/main" "$@"
EOF
chmod 755 "$SHORTCUT_PATH"

# 9. ดาวน์โหลด HotdogControl.apk (และติดตั้งอัตโนมัติถ้ามี Root)
if [ -d "/sdcard/Download" ]; then
    if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/HotdogControl.apk" ]; then
        cp "$SCRIPT_DIR/HotdogControl.apk" "$APK_DST" 2>/dev/null || true
    else
        echo -e "\033[1;34m[+] กำลังดาวน์โหลด HotdogControl.apk...\033[0m"
        curl -fsSL "$APK_URL" -o "$APK_DST.tmp" && mv "$APK_DST.tmp" "$APK_DST" || rm -f "$APK_DST.tmp"
    fi
    if [ -f "$APK_DST" ]; then
        if command -v su >/dev/null 2>&1 && su -c "id" >/dev/null 2>&1; then
            echo -e "\033[1;34m[+] ตรวจพบ Root — กำลังติดตั้ง HotdogControl.apk อัตโนมัติ...\033[0m"
            su -c "pm install -r '$APK_DST'" >/dev/null 2>&1 || true
            su -c "pm grant com.hotdog.control com.termux.permission.RUN_COMMAND" >/dev/null 2>&1 || true
            echo -e "\033[1;32m[+] ติดตั้ง HotdogControl.apk + ให้สิทธิ์ RUN_COMMAND สำเร็จ!\033[0m"
        else
            echo -e "\033[1;33m[i] บันทึกแอปไว้ที่: $APK_DST (แตะติดตั้งแล้วเปิดใช้งานได้ทันที)\033[0m"
        fi
    fi
fi

echo -e "\033[1;32m[+] ติดตั้งสำเร็จ! พิมพ์ 'hotdog' หรือเปิดแอป Hotdog Control ได้ทันที\033[0m"

if [ "$NO_RUN" = "1" ]; then
    exit 0
fi

sleep 1
cd "$INSTALL_DIR"
exec "$BIN_PATH"
