from pathlib import Path
import shutil
root = Path('upstream/aether/src/modes')
p = root/'mod.rs'
s = p.read_text(); assert 'pub mod masque;' in s
p.write_text(s.replace('pub mod masque;', 'pub mod masque;\n#[cfg(target_os = "linux")]\nmod native_tun;',1))
p = root/'masque.rs'; s = p.read_text(); start = s.index('pub(crate) async fn run_masque_tunnel('); pos = s.index('    let h2 = masque_h2::enabled();',start)
s = s[:pos]+'''    #[cfg(target_os = "linux")]
    if crate::settings::var("AETHER_NATIVE_TUN").ok().as_deref() == Some("1") {
        if masque_h2::enabled() || crate::handoff::via().is_some() {
            return Err(AetherError::Masque("native alpha supports direct HTTP/3 only".into()));
        }
        return super::native_tun::run(identity, peer, ech, noize).await;
    }
'''+s[pos:]; p.write_text(s)
shutil.copyfile('native_tun.rs',root/'native_tun.rs')
