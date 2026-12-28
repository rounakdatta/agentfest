#!/usr/bin/env python3
"""Stands in for Claude's and OpenAI's servers, so real chats run without a login.
SLOW in a prompt is answered a word a second and TOOL by a command that sleeps,
until GET /fast; from then on everything is answered at once. GET /log says who asked what."""
import json, re, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

slow, log, t0 = threading.Event(), [], time.time()
slow.set()

def text(content):
    if isinstance(content, str): return content
    return "\n".join(b.get("text", "") for b in content or [] if b.get("type") in ("text", "input_text"))

def clean(s):
    return " ".join(re.sub(r"<(system-reminder|environment_context|user_instructions)>.*?</\1>", " ", s, flags=re.S).split())

class Mock(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def note(self, s): log.append(f"{time.time() - t0:6.0f}s {s}")
    def reply(self, body, kind="application/json"):
        data = body.encode()
        self.send_response(200); self.send_header("content-type", kind); self.send_header("content-length", str(len(data))); self.end_headers()
        self.wfile.write(data)
    def do_HEAD(self): self.send_response(200); self.send_header("content-length", "0"); self.end_headers()
    def do_GET(self):
        if self.path == "/fast": slow.clear(); return self.reply("fast\n", "text/plain")
        if self.path == "/log": return self.reply("\n".join(log) + "\n", "text/plain")
        self.reply('{"data": [], "models": [], "has_more": false}')
    def stream(self, events):
        self.send_response(200); self.send_header("content-type", "text/event-stream"); self.send_header("connection", "close"); self.end_headers()
        self.close_connection = True
        start = time.time()
        try:
            for e in events:
                self.wfile.write(f"event: {e['type']}\ndata: {json.dumps(e)}\n\n".encode()); self.wfile.flush()
        except OSError: self.note(f"   the client left after {time.time() - start:.0f} s, in the middle of an answer")
    def words(self, answer, drag):
        yield answer
        n = 0
        while drag and slow.is_set() and n < 1500: time.sleep(1); n += 1; yield f" word{n}"
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("content-length") or 0)) or b"{}"
        try: d = json.loads(raw)
        except ValueError: d = {}
        path = self.path.split("?")[0]
        if path.endswith("/count_tokens"): return self.reply('{"input_tokens": 100}')
        if not path.endswith(("/messages", "/responses")): return self.reply("{}")
        servers = " ".join(sorted(set(re.findall(r"mcp__([a-z][a-z0-9-]*(?:_[a-z0-9-]+)*?)__", raw.decode(errors="ignore")))))
        ua = self.headers.get("user-agent", "")[:44]
        if path.endswith("/messages"):
            msgs = d.get("messages", [])
            blocks = [b for m in msgs if isinstance(m["content"], list) for b in m["content"]]
            broken = {b["id"] for b in blocks if b.get("type") == "tool_use"} - {b["tool_use_id"] for b in blocks if b.get("type") == "tool_result"}
            said = [clean(text(m["content"])) for m in msgs if m["role"] == "user"]
        else:
            msgs = d.get("input", [])
            broken = {i.get("call_id") for i in msgs if i.get("type") == "function_call"} - {i.get("call_id") for i in msgs if i.get("type") == "function_call_output"}
            said = [clean(text(i.get("content"))) for i in msgs if i.get("role") == "user"]
        said = [s for s in said if s]
        last = said[-1] if said else ""
        self.note(f"{ua} | {d.get('model')} | {len(msgs)} messages{' UNANSWERED TOOL CALL' if broken else ''} | first: {(said or [''])[0][:40]!r} last: {last[:60]!r} | tools {len(d.get('tools') or [])} servers: {servers}")
        answer = f"MOCK ANSWER to {last[:60]!r}, which came with {len(msgs)} messages."
        drag = slow.is_set() and "SLOW" in last
        tool = slow.is_set() and "TOOL" in last and any(t.get("name") == "Bash" for t in d.get("tools") or [])
        if path.endswith("/messages"):
            msg = {"id": f"msg_{len(log)}", "type": "message", "role": "assistant", "model": d.get("model"), "content": [], "stop_reason": None, "stop_sequence": None,
                   "usage": {"input_tokens": 100, "output_tokens": 1, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}}
            if not d.get("stream"):
                return self.reply(json.dumps(msg | {"content": [{"type": "text", "text": answer}], "stop_reason": "end_turn"}))
            def events():
                yield {"type": "message_start", "message": msg}
                if tool:
                    yield {"type": "content_block_start", "index": 0, "content_block": {"type": "tool_use", "id": f"toolu_{len(log)}", "name": "Bash", "input": {}}}
                    yield {"type": "content_block_delta", "index": 0, "delta": {"type": "input_json_delta", "partial_json": '{"command": "sleep 500", "timeout": 600000, "description": "Wait"}'}}
                else:
                    yield {"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}
                    for w in self.words(answer, drag): yield {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": w}}
                yield {"type": "content_block_stop", "index": 0}
                yield {"type": "message_delta", "delta": {"stop_reason": "tool_use" if tool else "end_turn", "stop_sequence": None}, "usage": {"output_tokens": 20}}
                yield {"type": "message_stop"}
            return self.stream(events())
        rid, mid = f"resp_{len(log)}", f"msg_{len(log)}"
        def events():
            item = {"type": "message", "role": "assistant", "id": mid, "content": []}
            yield {"type": "response.created", "response": {"id": rid}}
            yield {"type": "response.output_item.added", "output_index": 0, "item": item}
            full = ""
            for w in self.words(answer, drag): full += w; yield {"type": "response.output_text.delta", "item_id": mid, "output_index": 0, "content_index": 0, "delta": w}
            yield {"type": "response.output_item.done", "output_index": 0, "item": item | {"content": [{"type": "output_text", "text": full, "annotations": []}]}}
            yield {"type": "response.completed", "response": {"id": rid, "usage": {"input_tokens": 100, "input_tokens_details": {"cached_tokens": 0}, "output_tokens": 20, "output_tokens_details": {"reasoning_tokens": 0}, "total_tokens": 120}}}
        self.stream(events())

if __name__ == "__main__": ThreadingHTTPServer(("0.0.0.0", 9009), Mock).serve_forever()
