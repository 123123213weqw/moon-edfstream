///|
extern "js" fn load(path : String) -> Bytes =
  #| path => {
  #|   const fs = process.getBuiltinModule('fs');
  #|   let fd;
  #|   try {
  #|     fd = fs.openSync(path, 'r');
  #|     const stat = fs.fstatSync(fd);
  #|     if (!stat.isFile() || stat.size > 64000000) return new Uint8Array();
  #|     const data = fs.readFileSync(fd);
  #|     return data.length <= 64000000 ? new Uint8Array(data) : new Uint8Array();
  #|   } catch { return new Uint8Array(); }
  #|   finally { if (fd !== undefined) fs.closeSync(fd); }
  #| }

///|
extern "js" fn save(path : String, data : Bytes) -> Bool =
  #| (path, data) => {
  #|   const fs = process.getBuiltinModule('fs');
  #|   const p = process.getBuiltinModule('path');
  #|   let directory;
  #|   try {
  #|     const target = p.resolve(path);
  #|     directory = fs.mkdtempSync(p.join(p.dirname(target), '.moon-edf-'));
  #|     const staging = p.join(directory, 'recording.edf');
  #|     fs.writeFileSync(staging, data, {flag: 'wx'});
  #|     fs.linkSync(staging, target);
  #|     return true;
  #|   } catch { return false; }
  #|   finally {
  #|     if (directory) {
  #|       try { fs.unlinkSync(p.join(directory, 'recording.edf')); } catch {}
  #|       try { fs.rmdirSync(directory); } catch {}
  #|     }
  #|   }
  #| }

///|
extern "js" fn status(value : Int32) -> Unit =
  #| value => { process.exitCode = value; }

///|
fn main {
  try {
    let args = @env.args()
    if args.length() < 4 {
      fail(
        "usage: read|inspect input.edf; write input.json new.edf; roundtrip input.edf new.edf; clip input.edf new.edf first count 0,1",
      )
    }
    let operation = args[2]
    let recording = if operation == "write" {
      @edf.from_json(@json.parse(@utf8.decode(load(args[3])[:])))
    } else {
      @edf.read(load(args[3]))
    }
    if (operation == "read" || operation == "inspect") && args.length() == 4 {
      println(recording.to_json(samples=operation == "read").stringify())
      return
    }
    let output = if operation == "clip" && args.length() == 8 {
      let indices = if args[7] == "none" {
        []
      } else {
        args[7]
        .split(",")
        .to_array()
        .map(fn(value) raise { @string.parse_int(value) })
      }
      recording.clip(
        @string.parse_int(args[5]),
        @string.parse_int(args[6]),
        indices,
      )
    } else if (operation == "write" || operation == "roundtrip") &&
      args.length() == 5 {
      recording
    } else {
      fail("invalid command or argument count")
    }
    let bytes = output.encode()
    if !save(args[4], bytes) {
      fail("cannot create new output file " + args[4])
    }
    println(
      Json::object({
        "ok": Json(true),
        "bytes": Json(bytes.length()),
        "records": Json(output.record_count()),
        "signals": Json(output.signals().length()),
      }).stringify(),
    )
  } catch {
    error => {
      let reason = match error {
        @edf.Invalid(message) | @edf.Limit(message) => message
        _ => error.to_string()
      }
      println(
        Json::object({ "ok": Json(false), "error": Json(reason) }).stringify(),
      )
      status(1)
    }
  }
}
