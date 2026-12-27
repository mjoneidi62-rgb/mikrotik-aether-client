# Aether Native Alpha 3 Alpine Lite — ARM64
نسخه پیشنهادی آزمایشی، بدون تغییر فایل‌های فعلی یا انتشار خودکار.

## مبنا
مخزن: https://github.com/mjoneidi62-rgb/mikrotik-aether-client
* Dockerfile.native3، entrypoint-native3.sh، native_tun3.rs، apply-native3.py و README-alpha3.md روی main بررسی شدند؛ آخرین کامیت فایل‌های Native3: 4339694705a5913215ffe886ec0080fdc775ca73
* workflow موجود: .github/workflows/build-native-alpha3.yml (fd0775cd1d790abd46855e883566448b14c42fbb)
* Upstream: https://github.com/CluvexStudio/Aether/blob/v2.5.0/aether/Cargo.toml
* upstream v2.5.0: 88393a60b4976f334446ce59f125fa7426fa4ec7
* ایمیج مبنا طبق workflow موجود: ghcr.io/mjoneidi62-rgb/mikrotik-aether-client:v2.5.0-native-alpha.3-arm64
* هدف: hAP ax3 / RouterOS 7.24.2 / ARM64 / 87.8 MiB NAND آزاد / 652.4 MiB RAM آزاد.

## معماری و تصمیم طراحی
این نسخه Alpine خالص از نظر libc نیست: ابزارهای Alpine از musl و باینری Aether از همان ABI ایمیج مبنا استفاده می‌کند. کتابخانه‌های ELF موردنیاز با ldd در محیط Debian استخراج می‌شوند؛ در صورت وجود glibc، loader واقعی و مسیرهای اصلی آن حفظ می‌شوند. از gcompat و libc6-compat به عنوان جایگزین کامل glibc استفاده نمی‌کنیم. کتابخانه‌های NSS معمول و در صورت نیاز providerهای OpenSSL نیز کپی می‌شوند. ldd همه بارگذاری‌های پویا (dlopen) را تضمین نمی‌کند؛ اتصال واقعی H2 و H3 و DNS لازم است.

باینری و entrypoint با SHA-256 مقایسه می‌شوند. هیچ RUSTFLAGS، Cargo profile، feature، تغییر سورس، strip اضافی یا UPX اعمال نشده است. اصل باینری بر پایه opt-level=3، LTO fat، codegen-units=1، panic=unwind و strip=true ساخته شده است.

وابستگی‌های native اصلی upstream عبارت‌اند از Quiche + BoringSSL، boring/tokio-boring، Ring، libc، Tokio و smoltcp. Dockerfile فعلی Go، clang، cmake، perl و libssl-dev را در مرحله build نصب می‌کند؛ Cargo.toml به تنهایی نیاز runtime به آنها را ثابت نمی‌کند. اگر نسخه musl خالص بخواهیم باید روی builder ARM64 با Rust target aarch64-unknown-linux-musl و ابزارهای C/C++/Go مناسب BoringSSL/Quiche، بدون تغییر پروفایل، یک Build مستقل انجام دهیم و سازگاری TLS و TUN سنجیده شود؛ این کار انجام نشده است.

Alpine 3.23 به عنوان شاخه مشخص انتخاب شده. بسته‌های ca-certificates، iproute2-minimal (ip کامل)، iptables، iptables-legacy و iputils-ping نصب می‌شوند. BusyBox shell و awk جایگزین ابزارهای پایه Debian هستند. iptables و افزونه‌های xtables کامل عمداً نگه داشته شده‌اند، چون conntrack، MASQUERADE و TCPMSS ضروری‌اند. وجود ping برای Watchdog ضروری است. هیچ Go/Rust compiler وارد runtime نمی‌شود.

### قابلیت‌ها
- H2 و H3، auto، AETHER_SCAN_MODE و AETHER_SCAN_RANGE، Watchdog، cooldown و backoff: بدون تغییر کد.
- Native TUN IPv4، TCP/UDP لایه ۳، NAT، جدول 200، blackhole و IPv6 forwarding drop: entrypoint و برنامه اصلی بدون تغییر. Native3 خود IPv6 forwarding ندارد.
- SOCKS/HTTP: باینری اصلی بدون تغییر است؛ اما Native3 به طور پیش‌فرض وارد مسیر مستقیم TUN می‌شود و نباید فرض کرد listenerهای SOCKS/HTTP در همین حالت همزمان فعال هستند. SOCKS/HTTP را فقط در حالت اصلی مناسب همان باینری بررسی کنید؛ این بسته قابلیت تازه‌ای اضافه نمی‌کند.
- تنظیمات AETHER_* و /data بدون تغییر. در Native3، auto با H3 شروع می‌کند و هنگام شکست scan/watchdog جابه‌جا می‌شود؛ forced peer رفتار strict دارد.

## فایل‌ها و نصب در مخزن
این چهار فایل جدید را با حفظ مسیرها در یک کپی محلی یا branch آزمایشی قرار دهید:
- Dockerfile.native3-lite
- lite/collect-runtime.sh
- lite/measure.py
- .github/workflows/build-native-alpha3-lite.yml

هیچ فایل موجودی جایگزین نمی‌شود. ابتدا diff را بخوانید؛ اجرای workflow دستی است. GitHub برای workflow_dispatch نیاز دارد فایل workflow در default branch موجود باشد؛ تا زمان تأیید شما چیزی commit/push نشده است. اگر نمی‌خواهید default branch را تغییر دهید، می‌توانید Build را روی ماشین ARM64 یا Docker Desktop دارای پشتیبانی ARM64 اجرا کنید. در GitHub Actions، workflow ورودی publish=false را پیش‌فرض دارد. برای انتشار عمومی بعداً مجوزها و شرایط AGPL/GPL/LGPL، سورس متناظر دقیق Aether به همراه patchها و کتابخانه‌های بازتوزیع‌شده را بررسی و در دسترس قرار دهید. گزارش package versions کمک می‌کند اما جایگزین تکالیف انتشار سورس و مجوز نیست.

## GitHub Actions
1. بعد از مرور و تأیید، فایل‌ها را در مخزن قرار دهید.
2. Actions → Build Native Alpha 3 Lite ARM64 → Run workflow؛ publish=false.
3. Runner ARM64 واقعی، ایمیج original را pull می‌کند و digest اصلی را ثبت می‌کند. Lite از همان باینری می‌سازد.
4. خروجی --help، ldd، hash و ابزارهای شبکه بررسی می‌شود؛ تست netfilter در namespace ایزوله انجام می‌شود (نه روی RouterOS).
5. فایل size-report.json در artifact native3-lite-arm64-diagnostics قرار می‌گیرد. حجم rootfs tar و مجموع image layers هر دو بررسی می‌شوند؛ سقف سخت زیر 40 MiB.
6. gzip آزمایشی rootfs تخمین حجم دانلود است، نه حجم واقعی لایه‌های GHCR. فضای مصرفی RouterOS می‌تواند متفاوت باشد. همراه با فضای موقت، حداقل 20 MiB حاشیه هدف گرفته‌ایم.
7. در صورت قبولی، Docker archive در artifact aether-native3-lite-arm64-image آماده است. انتشار فقط با publish=true و عبور همه تست‌ها؛ ابتدا توصیه می‌شود گزارش را مرور کنید.
8. تگ مستقل: ghcr.io/mjoneidi62-rgb/mikrotik-aether-client:v2.5.0-native-alpha.3-lite-arm64

## Build محلی (Docker ARM64 / Buildx با emulation)
از ریشه مخزن/پوشه بسته:
```bash
docker pull --platform linux/arm64 ghcr.io/mjoneidi62-rgb/mikrotik-aether-client:v2.5.0-native-alpha.3-arm64
docker buildx build --platform linux/arm64 --load -f Dockerfile.native3-lite -t aether-native3-lite:test .
docker run --rm --platform linux/arm64 --entrypoint /usr/local/bin/aether aether-native3-lite:test --help
docker run --rm --platform linux/arm64 --entrypoint cat aether-native3-lite:test /usr/share/aether-lite/ldd.txt
docker image inspect --format '{{.Size}}' aether-native3-lite:test
docker create --name aether-lite-size aether-native3-lite:test
docker export aether-lite-size -o rootfs.tar
docker rm aether-lite-size
python3 lite/measure.py rootfs.tar --image-bytes "$(docker image inspect --format '{{.Size}}' aether-native3-lite:test)"
```
از همین tag در دو پلتفرم با معماری متفاوت استفاده نکنید. دستورات shell بالا Bash هستند؛ در Windows PowerShell فرمان python3 و syntax متغیر را مطابق سیستم تنظیم کنید.

## تست روی hAP ax3 (بعد از موفقیت Build)
قبل از تغییر، تنظیمات فعلی را backup و export کنید. مسیرهای root-dir و tmpdir موجود را کنترل کنید و روی NAND فایل‌های غیرضروری این پروژه را تنها پس از اطمینان از توقف دانلود پاک کنید.
```routeros
/system/resource/print
/container/config/print
/container/print detail
/file/print detail
```
از یک VETH/ENV جداگانه تستی استفاده کنید، یا کانتینر قبلی را متوقف و VETH آن را موقتاً به Lite اختصاص دهید. همزمان دو کانتینر روی یک VETH یا /data مشترک اجرا نکنید. root-dir یکتا مثل aether-lite-root تنظیم کنید. اگر تگ منتشر شده و registry فعلی مناسب GHCR است، نمونه (نام اینترفیس و ENV را با مقادیر واقعی جایگزین کنید):
```routeros
/container/add remote-image=ghcr.io/mjoneidi62-rgb/mikrotik-aether-client:v2.5.0-native-alpha.3-lite-arm64 interface=veth-aether-lite root-dir=aether-lite-root envlist=aether-lite logging=yes start-on-boot=no
```
اگر نصب با فایل انجام می‌دهید، فضای فایل tar به علاوه استخراج و سربار NAND لازم است. پس از نصب موفق و توقف عملیات Extract، archive را حذف کنید. نصب registry معمولاً بهتر است. /container/config tmpdir را بدون بررسی وضعیت دیگر کانتینرها تغییر ندهید. mount /data موجود را تنها در صورتی به اشتراک بگذارید که کانتینر پیشین متوقف است و از داده‌ها backup دارید.

برای تست ابتدا از H2 و تنظیمات آشنای قبلی استفاده کنید (ENV واقعی در روتر):
```text
AETHER_TRANSPORT=h2
AETHER_SCAN_MODE=turbo
AETHER_MASQUE_MTU=1280
```
پس از Start، با /container/shell وارد کانتینر تست شوید:
```sh
ip -4 addr show dev tun0
ip -4 route show table 200
ip -4 rule show
iptables -S FORWARD
iptables -t nat -S
iptables -t mangle -S
ping -4 -I tun0 -c 3 -W 2 172.16.0.1
```
برای بررسی TCP/UDP از یک کلاینت که فقط ترافیک تستش به VETH route شده آزمایش کنید: HTTPS به https://www.cloudflare.com/cdn-cgi/trace و DNS UDP به resolver انتخابی. سپس H3 و auto، reconnect، watchdog، تغییر peer و 3 بار stop/start را تست کنید. قطع H3 روی اپراتور مسئله شبکه است نه الزاماً Lite. تست DNS و گواهی TLS نیز مهم است. در زمان شکست کنترل‌شده تونل، ترافیک تست لایه 3 نباید مستقیم از WAN خارج شود؛ این شرط را با مشاهده ترافیک و route تأیید کنید. ترافیک management روتر را وارد تست نکنید. پس از بررسی، logging را بر اساس نیاز کاهش دهید و start-on-boot را فقط پس از موفقیت فعال کنید. در صورت خطا route تست را بردارید و کانتینر قبلی را برگردانید.

## محدودیت واقعی این تحویل
محیط فعلی x86_64 است و Docker/Podman/Buildah در دسترس نیستند؛ pull GitHub CLI نیز به دلیل زنجیره گواهی شبکه موفق نشد. سورس‌ها در GitHub با مرورگر خوانده شدند. image واقعی GHCR، خروجی ldd، اندازه باینری، Build، اجرای ARM64 و تست RouterOS هنوز تایید نشده‌اند. این بسته یک candidate قابل Build و دارای gate است، نه image تایید شده. تخمین اولیه بر اساس Alpine + ابزارهای شبکه + کتابخانه‌های مورد نیاز + باینری است و زیر 40 MiB تضمین نشده. اگر حجم از هدف بیشتر شد، ابتدا گزارش largest_regular_files را بررسی کنید؛ گزینه بعدی بسته‌بندی glibc مینیمال بدون Alpine یا Build musl خالص است، نه حذف کورکورانه watchdog/iptables.
