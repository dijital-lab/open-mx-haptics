//! Gives the notification watcher an icon, a manifest and the details Windows
//! shows for a file: name, version and who made it. Task Manager lists it
//! under Startup apps by these. The command-line helper has no window and is
//! never listed anywhere, so it is left as the compiler makes it.
fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-changed=assets/open-mx-haptics.ico");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    let mut resource = winresource::WindowsResource::new();
    resource
        .set_icon("assets/open-mx-haptics.ico")
        .set("ProductName", "Open MX Haptics")
        .set("FileDescription", "Open MX Haptics")
        .set("CompanyName", "dijital lab")
        .set("LegalCopyright", "MIT OR Apache-2.0, dijital lab")
        .set_manifest(MANIFEST);
    resource
        .compile_for("mx-haptic-watch")
        .expect("the Windows resources could not be compiled");
}

/// Runs as the user who started it, never elevated.
const MANIFEST: &str = r#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3">
    <security>
      <requestedPrivileges>
        <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
      </requestedPrivileges>
    </security>
  </trustInfo>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
    <application>
      <supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
    </application>
  </compatibility>
</assembly>
"#;
