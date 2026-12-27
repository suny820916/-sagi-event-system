"""SAGI VOICE local QA. Loopback only; user media stays on this computer."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import base64, json, os, tempfile, threading, webbrowser, argparse
from qa_core import compare

HERE=Path(__file__).resolve().parent
MAX_FILE=30*1024*1024
MAX_JSON=42*1024*1024
MODEL_LOCK=threading.Lock()
_models={}
MODEL="small"

def transcribe(path, requested):
    from faster_whisper import WhisperModel
    from faster_whisper.audio import decode_audio
    audio=decode_audio(str(path),sampling_rate=16000)
    duration=len(audio)/16000
    if duration<.2 or duration>600: raise ValueError("音频须为 0.2 秒至 10 分钟")
    devices=["cuda","cpu"] if requested=="auto" else [requested]
    errors=[]
    for device in devices:
        try:
            key=(device,MODEL)
            if key not in _models:
                _models[key]=WhisperModel(MODEL,device=device,compute_type="float16" if device=="cuda" else "int8")
            stream,info=_models[key].transcribe(audio,language="zh",task="transcribe",
                beam_size=5,temperature=0.0,word_timestamps=True,condition_on_previous_text=False,
                vad_filter=True,vad_parameters={"min_silence_duration_ms":350})
            segments=[]
            for s in stream:
                segments.append({"text":s.text,"start":s.start,"end":s.end,
                    "words":[{"word":w.word,"start":w.start,"end":w.end,"probability":w.probability} for w in (s.words or [])]})
            return segments,duration,device,errors
        except Exception as e:
            _models.pop((device,MODEL),None)
            errors.append(device+": "+str(e)[:220])
    raise RuntimeError("识别模型未就绪："+ "；".join(errors))

class Handler(BaseHTTPRequestHandler):
    def valid_host(self):
        return self.headers.get("Host","") in {f"127.0.0.1:{self.server.server_port}",f"localhost:{self.server.server_port}"}
    def respond(self,data,status=200):
        raw=json.dumps(data,ensure_ascii=False,allow_nan=False).encode()
        self.send_response(status); self.send_header("Content-Type","application/json; charset=utf-8")
        self.send_header("Cache-Control","no-store"); self.send_header("Content-Length",str(len(raw)))
        self.end_headers(); self.wfile.write(raw)
    def do_GET(self):
        if not self.valid_host(): return self.respond({"error":"仅允许本机访问"},403)
        if self.path=="/health": return self.respond({"ok":True,"model":MODEL,"local":True})
        if self.path not in ("/","/index.html"): return self.respond({"error":"Not found"},404)
        raw=(HERE/"index.html").read_bytes()
        self.send_response(200); self.send_header("Content-Type","text/html; charset=utf-8")
        self.send_header("Cache-Control","no-store"); self.send_header("Content-Length",str(len(raw)))
        self.end_headers(); self.wfile.write(raw)
    def do_POST(self):
        if not self.valid_host() or self.headers.get("Origin") != "http://"+self.headers.get("Host",""):
            return self.respond({"error":"仅允许本机页面提交"},403)
        if self.path!="/api/check": return self.respond({"error":"Not found"},404)
        if self.headers.get("Content-Type","").split(";")[0]!="application/json":
            return self.respond({"error":"请求格式错误"},415)
        try: size=int(self.headers.get("Content-Length","0"))
        except ValueError: size=0
        if not 0<size<=MAX_JSON: return self.respond({"error":"文件超出 30 MB 或请求无效"},413)
        if not MODEL_LOCK.acquire(blocking=False): return self.respond({"error":"正在质检另一段音频"},429)
        try:
            req=json.loads(self.rfile.read(size))
            reference=req.get("reference","")
            if not isinstance(reference,str) or not reference.strip() or len(reference)>30000: raise ValueError("请提供有效原稿")
            device=req.get("device","auto")
            if device not in ("auto","cuda","cpu"): raise ValueError("无效设备")
            data=base64.b64decode(req.get("audio",""),validate=True)
            if not 0<len(data)<=MAX_FILE: raise ValueError("文件须小于 30 MB")
            with tempfile.TemporaryDirectory(prefix="sagi_qa_") as work:
                p=Path(work)/"source.media"; p.write_bytes(data)
                seg,duration,used,warnings=transcribe(p,device)
                result=compare(reference,seg,duration)
                result.update({"engine":"faster-whisper-"+MODEL,"device":used,"warnings":warnings,"ok":True})
            self.respond(result)
        except (ValueError,TypeError,KeyError) as e: self.respond({"error":str(e)},400)
        except Exception as e: self.respond({"error":"质检失败："+str(e)[:500]},500)
        finally: MODEL_LOCK.release()

def main():
    global MODEL
    p=argparse.ArgumentParser(); p.add_argument("--port",type=int,default=8765)
    p.add_argument("--model",default="small",choices=["tiny","base","small","medium","large-v3","turbo"])
    p.add_argument("--no-browser",action="store_true"); args=p.parse_args(); MODEL=args.model
    srv=ThreadingHTTPServer(("127.0.0.1",args.port),Handler)
    url=f"http://127.0.0.1:{args.port}/"; print("SAGI VOICE QA:",url,flush=True)
    if not args.no_browser: threading.Timer(.5,lambda:webbrowser.open(url)).start()
    srv.serve_forever()
if __name__=="__main__": main()
