# Aether Native3 — Optimized IPQ5018 ARM32 (L009)
نسخه مستقل آزمایشی برای MikroTik L009UiGS با RouterOS ARM32؛ برای ARM64 یا Cortex-A7 نیست. این بسته الحاقی به فایل‌های موجود native_tun3.rs، apply-native3.py، entrypoint-native3.sh و پوشه lite-armv7 از بسته قبلی نیاز دارد. فقط فایل‌های جدید را با حفظ مسیر به همان مخزن اضافه کنید.

مشخصات مشاهده‌شده: Qualcomm IPQ5018، دو هسته 800 MHz، implementer 0x51، part 0x801، NEON، VFPv4، VFPD32 و گزارش AES/PMULL/SHA1/SHA2/CRC32. Linux device tree آن را Cortex-A53 معرفی می‌کند؛ CPU ID Qualcomm اختصاصی است. هدف 32-bit hard-float باقی می‌ماند (linux/arm/v7, armv7-unknown-linux-gnueabihf).

## تصمیم ساخت
Aether v2.5.0 commit 88393a60b4976f334446ce59f125fa7426fa4ec7، patch Native3 موجود، تنظیمات release بدون تغییر، runtime Alpine 3.23 و glibc closure. تنظیم اختصاصی:
- Rust: -C target-cpu=cortex-a53 -C target-feature=+neon
- C/C++: -mcpu=cortex-a53 -mfpu=neon-fp-armv8 -mfloat-abi=hard

به طور عمدی رمزنگاری یا cipher را تغییر نداده‌ایم و crypto extension را اجباری نکرده‌ایم. BoringSSL می‌تواند runtime dispatch را با HWCAP/HWCAP2 انجام دهد؛ اینکه در باینری Aether این مسیر فعال است، با Build/Cargo tree و تست واقعی مشخص می‌شود. از native CPU flags در QEMU استفاده نشده. Single tunnel و مسیر TUN تغییر نکرده تا A/B اثر flags را مستقل بسنجد.

Guard قبل از entrypoint فقط fingerprint دقیق IPQ5018 و قابلیت‌های ARM32 واقعی در auxiliary vector را می‌پذیرد. /proc/self/auxv توسط od 32-bit خوانده می‌شود و AT_HWCAP و AT_HWCAP2 بررسی می‌شوند؛ در صورت عدم دسترسی یا mismatch، کانتینر متوقف و نسخه Lite عمومی پیشنهاد می‌شود. Guard را روی روتر دور نزنید.

## مراحل
1. فایل‌ها را در ریشه مخزن با ساختار پوشه‌ها آپلود کنید؛ هیچ نسخه قبلی حذف نشود.
2. GitHub Actions → Build Native Alpha 3 Optimized IPQ5018 ARM32. ابتدا publish=false و free_mib=0 (عدم فرض فضای USB؛ اگر ظرفیت آزاد USB را دقیق می‌دانید آن را وارد کنید). Build در runner ARM64 + QEMU arm انجام می‌شود.
3. گزارش‌های ldd، cargo-tree، optimized-build.txt، اندازه ایمیج و تست ابزار شبکه را مرور کنید. گیت زیر 40 MiB و حاشیه اختیاری 20 MiB برای نصب پابرجاست. پس از تأیید، publish=true را اجرا کنید. قبل از بازتوزیع عمومی تعهدات AGPL/GPL/LGPL و سورس متناظر دقیق را رعایت کنید.
4. تگ مستقل ghcr.io/mjoneidi62-rgb/mikrotik-aether-client:v2.5.0-native-alpha.3-opt-ipq5018-armv7
5. روی USB هم root-dir و هم tmpdir و /data مناسب را قرار دهید؛ نام دیسک را از /disk/print و /container/config/print بررسی کنید. tmpdir تنظیم سراسری است و هنگام عملیات دیگر تغییر نکند. هیچ مسیر فعلی را حذف نکنید. VETH و root-dir جدا؛ هنگام استفاده از mount مشترک فقط یک نمونه فعال.
6. entrypoint و CMD خالی؛ همان ENV اولیه H2, turbo, MTU 1280؛ start-on-boot=no.
7. در log باید پیام IPQ5018: ARM32 HWCAP ... confirmed قبل از Native3 دیده شود.
8. baseline: Lite ARMv7 با تنظیمات برابر و سپس Optimized. با aether-cpu-sample 10 و /tool/profile cpu=all اندازه بگیرید. در throughput ثابت CPU را مقایسه کنید؛ سپس throughput حداکثر و UDP/TCP، reconnect و kill switch. یک نمونه در هر زمان.
9. برای بررسی HWCAP از یک کانتینر ARM32 موجود (دستور فقط خواندنی):
    od -An -v -tu4 /proc/self/auxv | awk '{for(i=1;i<=NF;i++){if(!p){k=$i;p=1}else{if(k==16||k==26)print k,$i;p=0}}}'
AT_HWCAP2=26؛ پنج بیت پایین AES، PMULL، SHA1، SHA2 و CRC32 را نشان می‌دهند. مقدار 31 یعنی هر پنج بیت فعال‌اند؛ ممکن است بیت‌های دیگر هم وجود داشته باشند. اگر نتیجه ناقص بود، نسخه عمومی Lite اجرا شود تا علت مشخص شود.

## محدودیت
این یک candidate است، نه image تأیید شده. Build و performance روی L009 در این محیط انجام نشده؛ Docker/Rust در دسترس نبود. تست guard با داده ساختگی موفق بوده، ولی عملکرد حقیقی باید روی روتر تأیید شود. تگ موجود تا انتشار موفق قابل دانلود نیست. مخزن به صورت خودکار تغییر نکرد.
