import Foundation
import MotionKit

/// A single HTML file: every frame is pre-computed by the engine (path positions × yaw angles) and played in a canvas.
enum Preview {
    static let size = V2(400, 400)

    static func html(style: any FigureStyle, movements: [Movement], steps: Int, yaws: Int) -> String {
        let roles = FillRole.allCases
        var entries: [String] = []
        for m in movements {
            var frames: [String] = []
            for y in 0..<yaws {
                let cam = m.camera(yaw: mix(m.turn.lowerBound, m.turn.upperBound, Double(y) / Double(yaws - 1)))
                let view = Projector(fitting: m, camera: cam, size: size)
                for i in 0...steps {
                    let prims = MotionRenderer.primitives(m.scene(atProgress: Double(i) / Double(steps)), style: style, in: view)
                    frames.append("\"" + prims.map { p in
                        "\(roles.firstIndex(of: p.role)!),\(n(p.opacity)),\(p.stroke.map(n) ?? ""),\(pack(p.path))"
                    }.joined(separator: ";") + "\"")
                }
            }
            let table = (0..<240).map { String(format: "%.4f", m.tempo.progress(at: Double($0) / 240)) }.joined(separator: ",")
            entries.append("{\"name\":\"\(m.name)\",\"yaw\":\(m.view.yaw),\"from\":\(m.turn.lowerBound),\"to\":\(m.turn.upperBound),\"seconds\":\(m.tempo.duration),\"progress\":[\(table)],\"frames\":[\(frames.joined(separator: ","))]}")
        }
        let json = "[\(entries.joined(separator: ","))]"
        let packed = gzip(json)
        func colours(_ p: Palette) -> String { "[" + roles.map { "\"\(p.fill[$0] ?? "#F0F")\"" }.joined(separator: ",") + "]" }
        return page
            .replacingOccurrences(of: "%STYLE%", with: style.name)
            .replacingOccurrences(of: "%STEPS%", with: String(steps)).replacingOccurrences(of: "%YAWS%", with: String(yaws))
            .replacingOccurrences(of: "%LIGHT%", with: colours(.light(for: style.name))).replacingOccurrences(of: "%DARK%", with: colours(.dark(for: style.name)))
            .replacingOccurrences(of: "%GZ%", with: packed == nil ? "false" : "true")
            .replacingOccurrences(of: "%DATA%", with: packed ?? json)
    }

    /// Half-point grid, steps from point to point as single characters. `S` = smooth closed curve through its control
    /// points, `P`/`L` = closed/open polygon, `V` = plain SVG for anything else.
    private static func pack(_ path: VectorPath) -> String {
        var pts: [V2] = [], kinds = Set<String>(), closed = false
        for e in path.elements {
            switch e {
            case .move(let p): kinds.insert("m"); pts.append(p)
            case .line(let p): kinds.insert("l"); pts.append(p)
            case .quad(_, let c): kinds.insert("q"); pts.append(c)
            case .cubic: kinds.insert("c")
            case .close: closed = true
            }
        }
        let moves = path.elements.count { if case .move = $0 { true } else { false } }
        guard moves == 1, !kinds.contains("c"), !(kinds.contains("q") && (kinds.contains("l") || !closed)) else { return "V" + path.svg }
        if kinds.contains("q") { pts.removeFirst() }
        // Printable characters without the ones that JSON, HTML or this format use.
        let letters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$()*+-./:=?@[]^_{|}~")
        let half = letters.count / 2
        var s = kinds.contains("q") ? "S" : closed ? "P" : "L", x = 0, y = 0
        func put(_ d: Int) { if abs(d) < half { s.append(letters[d + half]) } else { s += "%\(d)%" } }
        for p in pts {
            let i = Int((p.x * 2).rounded()), j = Int((p.y * 2).rounded())
            put(i - x); put(j - y); x = i; y = j
        }
        return s
    }

    /// Uses the system gzip when there is one; the file stays readable without it, only larger.
    private static func gzip(_ s: String) -> String? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("motion-render-\(ProcessInfo.processInfo.processIdentifier).json")
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        p.arguments = ["-9nc", dir.path]
        p.standardOutput = out
        defer { try? FileManager.default.removeItem(at: dir) }
        guard (try? s.write(to: dir, atomically: true, encoding: .utf8)) != nil, (try? p.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? data.base64EncodedString() : nil
    }

    static let page = """
    <!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>MotionKit – %STYLE%</title><style>
    :root{--bg:#F2F2F7;--card:#FFF;--text:#111;--soft:#6C6C72}
    .dark{--bg:#000;--card:#1C1C1E;--text:#F5F5F7;--soft:#98989F}
    *{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:15px/1.4 -apple-system,Inter,Helvetica,sans-serif}
    main{max-width:960px;margin:0 auto;padding:16px}header{display:flex;gap:8px;align-items:center;margin-bottom:12px;flex-wrap:wrap}
    h1{font-size:20px;margin:0;flex:1}button{font:inherit;min-height:44px;padding:0 14px;border:0;border-radius:12px;background:var(--card);color:var(--text)}
    .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:12px}
    .card{background:var(--card);border-radius:16px;padding:12px}.card b{display:block}canvas{width:100%;aspect-ratio:1;touch-action:pan-y;cursor:grab;display:block}
    small{color:var(--soft)}</style></head><body><main><header><h1>%STYLE%</h1><button id="play">Pause</button><button id="turn">Turn</button><button id="theme">Dark</button></header>
    <div class="grid" id="grid"></div><p><small>Drag a figure to rotate it.</small></p></main>
    <script id="data" type="text/plain">%DATA%</script><script>
    const STEPS=%STEPS%,YAWS=%YAWS%,GZ=%GZ%,COL={light:%LIGHT%,dark:%DARK%};let dark=false,play=true,turn=false,clock=0,last=0;
    (async()=>{let t=document.getElementById('data').textContent;
    if(GZ){const b=Uint8Array.from(atob(t),c=>c.charCodeAt(0));t=await new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream('gzip'))).text()}
    const cards=JSON.parse(t).map(m=>{const d=document.createElement('div');d.className='card';d.innerHTML='<b></b><canvas></canvas>';d.querySelector('b').textContent=m.name;
    document.getElementById('grid').append(d);const c=d.querySelector('canvas');const s={m,c,yaw:m.yaw,x:null,key:''};
    c.onpointerdown=e=>{s.x=e.clientX;c.setPointerCapture(e.pointerId)};c.onpointermove=e=>{if(s.x!==null){s.yaw=Math.max(m.from,Math.min(m.to,s.yaw-(e.clientX-s.x)*.6));s.x=e.clientX}};
    c.onpointerup=c.onpointercancel=()=>s.x=null;return s});
    const cache=new Map();
    const AL='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$()*+-./:=?@[]^_{|}~',HF=AL.length>>1;
    function path(s){if(s[0]=='V')return new Path2D(s.slice(1));const v=[];for(let i=1;i<s.length;i++){if(s[i]=='%'){const e=s.indexOf('%',i+1);v.push(+s.slice(i+1,e));i=e}else v.push(AL.indexOf(s[i])-HF)}
    const q=[];let x=0,y=0;for(let i=0;i<v.length;i+=2){x+=v[i];y+=v[i+1];q.push([x/2,y/2])}const p=new Path2D(),n=q.length;
    if(s[0]=='S'){const l=q[n-1];p.moveTo((l[0]+q[0][0])/2,(l[1]+q[0][1])/2);q.forEach((a,i)=>{const b=q[(i+1)%n];p.quadraticCurveTo(a[0],a[1],(a[0]+b[0])/2,(a[1]+b[1])/2)});p.closePath()}
    else{q.forEach((a,i)=>i?p.lineTo(a[0],a[1]):p.moveTo(a[0],a[1]));if(s[0]=='P')p.closePath()}return p}
    function frame(m,i){const k=m.name+i;let f=cache.get(k);if(!f){f=m.frames[i].split(';').map(p=>{const a=p.split(',');return[+a[0],+a[1],a[2]?+a[2]:0,path(a[3])]});cache.set(k,f);if(cache.size>3000)cache.delete(cache.keys().next().value)}return f}
    function draw(now){const dt=Math.min(.1,(now-last)/1000);last=now;if(play)clock+=dt;
    for(const s of cards){const q=s.c.getBoundingClientRect();if(q.bottom<0||q.top>innerHeight)continue;if(turn&&s.x===null){s.d=s.d||1;s.yaw+=dt*25*s.d;if(s.yaw>s.m.to||s.yaw<s.m.from){s.d=-s.d;s.yaw=Math.max(s.m.from,Math.min(s.m.to,s.yaw))}}const r=devicePixelRatio||1,w=Math.round(s.c.clientWidth*r);
    const ph=clock/s.m.seconds%1,u=Math.round(s.m.progress[Math.floor(ph*240)]*STEPS),y=Math.round((s.yaw-s.m.from)/(s.m.to-s.m.from)*(YAWS-1)),key=[u,y,w,dark].join();
    if(key===s.key)continue;s.key=key;s.c.width=s.c.height=w;const g=s.c.getContext('2d');g.scale(w/400,w/400);g.lineCap=g.lineJoin='round';
    for(const[ro,op,st,p]of frame(s.m,y*(STEPS+1)+u)){g.globalAlpha=op;const c=COL[dark?'dark':'light'][ro];if(st){g.strokeStyle=c;g.lineWidth=st;g.stroke(p)}else{g.fillStyle=c;g.fill(p)}}}
    requestAnimationFrame(draw)}requestAnimationFrame(draw);window.setMotion=(c,y)=>{play=false;clock=c;cards.forEach(s=>{if(y!=null)s.yaw=y})};
    document.getElementById('play').onclick=e=>{play=!play;e.target.textContent=play?'Pause':'Play'};document.getElementById('turn').onclick=()=>turn=!turn;
    document.getElementById('theme').onclick=e=>{dark=!dark;document.body.className=dark?'dark':'';e.target.textContent=dark?'Light':'Dark'};window.ready=true})();
    </script></body></html>
    """
}
