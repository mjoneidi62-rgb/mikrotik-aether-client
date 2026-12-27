from pathlib import Path
import tempfile, struct, subprocess

HERE=Path(__file__).resolve().parent
sample="""processor : 0
Features : half thumb vfp neon vfpv4 vfpd32
vtstrm Features : aes pmull sha1 sha2 crc32
CPU implementer : 0x51
CPU part : 0x801
processor : 1
Features : half thumb vfp neon vfpv4 vfpd32
vtstrm Features : aes pmull sha1 sha2 crc32
CPU implementer : 0x51
CPU part : 0x801
Hardware : IPQ5018
"""
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/"cpuinfo"; a=Path(d)/"auxv"
    for name,cpu,h,h2,ok in [
        ("valid",sample,4096+65536+524288,31,True),
        ("wrong CPU",sample.replace("0x801","0xc07"),4096+65536+524288,31,False),
        ("wrong hardware",sample.replace("IPQ5018","IPQ4019"),4096+65536+524288,31,False),
        ("no NEON",sample,65536+524288,31,False),
        ("no AES",sample,4096+65536+524288,30,False),
        ("no VFPD32",sample,4096+65536,31,False),
        ("missing auxv",sample,0,0,False),
    ]:
        p.write_text(cpu)
        a.write_bytes(struct.pack("=6I",16,h,26,h2,0,0))
        r=subprocess.run(["sh",str(HERE/"check-cpu.sh"),str(p),str(a)],capture_output=True,text=True)
        assert (r.returncode==0)==ok,(name,r.stdout,r.stderr)
        print(name, "PASS")
