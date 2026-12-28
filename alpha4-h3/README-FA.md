# Native Alpha 4 H3 Performance R1 — آزمایشی IPQ5018 ARM32

مبنای پروژه: mikrotik-aether-client commit c1d27a94b6d1d49bf1a8a9c4ac62bb807c66e5b7 (سورس موجود در GitHub هنگام بررسی).
مبنای Aether: v2.5.0 commit 88393a60b4976f334446ce59f125fa7426fa4ec7.
این بسته فقط فایل‌های جدید اضافه می‌کند و به فایل‌های موجود Native3 و پوشه‌های lite-armv7 و optimized-ipq5018 متکی است. نسخه سالم قبلی تغییر نمی‌کند.

## تغییرات
* جلوگیری از clone و parsing هدر UDP فقط برای Trace وقتی Trace غیرفعال است؛ مسیر رمزنگاری و conn.recv بدون تغییر.
* استفاده مجدد از بافر خروجی flush؛ در حالت خاموش، تخصیص قبلی برقرار است.
* دریافت اختیاری چند UDP از صف Tokio (نه syscall batching): تعداد ۱ تا ۸، فقط بسته‌های حاضر در صف، بعد از آماده شدن اتصال، بدون انتظار برای کامل شدن گروه. در این حالت poll_h3، drain و flush بعد از حداکثر N بسته انجام می‌شوند. ممکن است روی pacing، latency و loss اثر داشته باشد؛ پیش‌فرض ۱.
* متریک‌های اختیاری ۱۰ ثانیه‌ای تعداد UDP، بایت، تعداد ورودی select، خطاهای conn.recv و زمان دیواری recv/drain/flush؛ این زمان CPU یا اندازه‌گیری مستقیم هزینه رمزنگاری نیست و شامل await در flush می‌شود؛ برای مقایسه سرعت خام خاموش باشد.
* بدون تغییر H2، watchdog، route/firewall، TLS/QUIC fingerprint، crypto، MTU، Cargo.lock، CPU guard، تنظیمات کامپایل و Native3 patch. وصله QUIC از نظر معماری مستقل است ولی Dockerfile فعلاً فقط برای L009/IPQ5018 طراحی شده.

## Build
۱. سه فایل جدید را در مسیر دقیق روی main یا یک branch آزمایشی آپلود کنید؛ README و LICENSE هم قابل آپلود هستند. هیچ فایل قبلی را حذف نکنید.
۲. Actions → Build Native Alpha 4 H3 Performance IPQ5018 ARM32.
۳. preflight_only=false، publish=false، free_mib=0 (USB).
۴. Artifact: native4-h3-ipq5018-armv7-candidate. فایل TAR داخل ZIP را با همان روش Native3 روی USB و root-dir /data مستقل نصب کنید. تنظیمات کانتینر سالم را دست نزنید. تست CI شبکه در QEMU ممکن است NOT VALIDATED باشد؛ اگر publish=false باشد این نتیجه به عنوان warning ثبت می‌شود، نه تأیید شبکه. اگر publish=true باشد شکست تست شبکه انتشار را مسدود می‌کند.
۵. اندازه هدف 40 MiB، فایل کاندید و SHA256 قبل از gate حفظ می‌شوند.

## تست A/B روی همان باینری
در همه تست‌ها: H3، MTU 1300، TOKIO_WORKER_THREADS=1، AETHER_PERF_PROFILE=low، یک سرور و یک روش ثابت، بدون اجرای btest روی L009. هر بار Restart و ۳۰ ثانیه گرم شدن و سه نمونه ۳۰ ثانیه‌ای. برای آزمایش هر دو نسخه از یک VETH/دیتا همزمان استفاده نکنید.
A: AETHER_H3_FASTPATH=0, AETHER_H3_RX_BATCH=1, AETHER_H3_METRICS=0 (مرجع رفتاری نزدیک Native3، نه باینری یکسان)
B: AETHER_H3_FASTPATH=1, AETHER_H3_RX_BATCH=1, AETHER_H3_METRICS=0
C: AETHER_H3_FASTPATH=1, AETHER_H3_RX_BATCH=4, AETHER_H3_METRICS=0
اگر C ناپایدار شد، به B یا A بازگردید. برای بررسی جداگانه، در بهترین حالت AETHER_H3_METRICS=1 و لاگ [alpha4-h3] را بفرستید.
داخل هر کانتینر: aether-cpu-sample 30. خروجی کامل شامل هر دو شمارنده TUN، CPU و سرعت سمت کلاینت.
معیار موفقیت: حداقل 10% کاهش CPU/Mbps یا 10% بهبود میانه سرعت در بار مشابه، بدون افت پایداری، اتصال مجدد، latency، IPv4، TCP/UDP/DNS. این هدف است، نه پیش‌بینی تضمینی.
در فاز بعد پس از داده‌های واقعی، pool بافر یا sendmmsg/recvmmsg بررسی می‌شود؛ در R1 پیاده نشده‌اند. برای انتشار باینری تغییر یافته، سورس متناظر، وصله‌ها و الزامات مجوز AGPL upstream را رعایت کنید. فایل LICENSE upstream همراه بسته قرار دارد.
