"""Live speaker diarization for Audar Capture.

Runs Audar-Diarization-V1 (NeMo Streaming Sortformer) incrementally on audio
as it arrives and serves it on loopback:

  GET  /health   {"status": "ok" | "starting"}
  WS   /stream   binary: s16le 16 kHz mono PCM, any chunk size
                 text:   {"type": "flush"} -> remaining audio is processed,
                         then {"type": "done"}
       replies:  {"type": "ready"}
                 {"type": "frames", "start": i, "probs": [[p0..p7], ...]}
                 one row per 80 ms frame, starting at frame i of the session

usage: python -I speaker_service.py <parent-pid> <port> <model-dir>
                                    [--site <dir>] [--fp32] [--device mps|cpu]
       python -I speaker_service.py convert <fp32.safetensors> <out.safetensors>
       python -I speaker_service.py check <model-dir> [--site <dir>]

convert writes the weights in half precision (the audio front end stays
fp32); check loads the model, runs it once and exits 0.

--site adds a package folder in front of the interpreter's own (the speaker
packages layered over the on-device speech model's runtime). The process
exits when its parent does. One stream at a time.
"""

import os
import site
import sys


def _use_site(path):
    before = list(sys.path)
    site.addsitedir(path)  # also runs the folder's .pth files
    added = [p for p in sys.path if p not in before]
    sys.path[:] = added + [p for p in sys.path if p not in added]


if "--site" in sys.argv:
    _use_site(sys.argv[sys.argv.index("--site") + 1])

import asyncio  # noqa: E402
import json  # noqa: E402
import threading  # noqa: E402
import time  # noqa: E402
from concurrent.futures import ThreadPoolExecutor  # noqa: E402

import numpy as np  # noqa: E402
import torch  # noqa: E402

SAMPLE_RATE = 16000
HOP = 160  # 10 ms feature hop
WIN_HALF = 256  # n_fft / 2: centred STFT frames reach this far

# NVIDIA's low-latency Streaming Sortformer setting: 6 x 80 ms chunks with
# 7 frames of look-ahead (1.04 s), a 188-frame FIFO and a 188-frame speaker cache.
STREAMING = dict(chunk_len=6, chunk_right_context=7, chunk_left_context=1,
                 fifo_len=188, spkcache_len=188, spkcache_update_period=144)


def load_model(model_dir, device, half):
    from nemo.collections.asr.models import SortformerEncLabelModel
    from omegaconf import OmegaConf, open_dict
    from safetensors.torch import load_file

    cfg = OmegaConf.load(os.path.join(model_dir, "config.yaml"))
    with open_dict(cfg):
        for k in ("train_ds", "validation_ds", "test_ds"):
            if k in cfg:
                cfg[k] = None
    model = SortformerEncLabelModel(cfg=cfg)
    weights = os.path.join(model_dir, "model.safetensors")
    state = load_file(weights)
    info = model.load_state_dict({k: v.float() for k, v in state.items()}, strict=True)
    assert not info.missing_keys and not info.unexpected_keys
    del state
    sm = model.sortformer_modules
    for k, v in STREAMING.items():
        setattr(sm, k, v)
    model = model.to(device).eval()
    if half:
        # Features stay fp32 (the STFT degrades in half precision); the
        # encoders and the speaker modules run in fp16.
        model.encoder.half()
        model.transformer_encoder.half()
        model.sortformer_modules.half()
    return model


class StreamingDiarizer:
    """Feeds audio in, gets speaker probabilities per 80 ms frame out.

    Features are computed per chunk over just the audio that chunk needs, and
    produce exactly what NeMo's whole-signal streaming loop produces.
    """

    def __init__(self, model, half):
        self.m = model
        self.half = half
        sm = model.sortformer_modules
        self.sub = sm.subsampling_factor  # 8 feature frames per 80 ms output frame
        self.chunk = sm.chunk_len * self.sub
        self.left = sm.chunk_left_context * self.sub
        self.right = sm.chunk_right_context * self.sub
        self.dtype = torch.float16 if half else torch.float32
        self.reset()

    def reset(self):
        self.audio = np.zeros(0, dtype=np.float32)
        self.base = 0  # global sample index of self.audio[0]
        self.stt = 0  # first feature frame of the next chunk
        self.frames_out = 0
        with self._dtype():
            self.state = self.m.sortformer_modules.init_streaming_state(
                batch_size=1, async_streaming=self.m.async_streaming, device=self.m.device)
            self.preds = torch.zeros((1, 0, self.m.sortformer_modules.n_spk), device=self.m.device)

    def _dtype(self):
        outer = self

        class _Ctx:
            def __enter__(self):
                self.prev = torch.get_default_dtype()
                torch.set_default_dtype(outer.dtype)

            def __exit__(self, *a):
                torch.set_default_dtype(self.prev)
        return _Ctx()

    @property
    def total_samples(self):
        return self.base + len(self.audio)

    def push(self, pcm16: bytes):
        if pcm16:
            x = np.frombuffer(pcm16, dtype="<i2").astype(np.float32) / 32768.0
            self.audio = np.concatenate([self.audio, x])
        out = []
        while True:
            end = self.stt + self.chunk
            # Samples needed for the last feature frame of this chunk's look-ahead.
            need = (end + self.right) * HOP + WIN_HALF
            if self.total_samples < need:
                break
            out += self._step(end, self.right)
        return out

    def flush(self):
        """Processes what is left as the end of the session."""
        n_feat = self.total_samples // HOP + 1
        out = []
        while self.stt < n_feat:
            end = min(self.stt + self.chunk, n_feat)
            out += self._step(end, min(self.right, n_feat - end), final_feat=n_feat)
        return out

    def _features(self, f0, f1, final_feat=None):
        """Feature frames [f0, f1) of the whole session's signal."""
        pre = self.m.preprocessor
        if f0 >= 2:
            s0 = (f0 - 2) * HOP  # frame centres stay on the global grid
            skip = 2
        else:
            s0, skip = 0, f0
        if final_feat is not None:
            s1 = self.total_samples
        else:
            s1 = f1 * HOP + WIN_HALF + HOP
        a = self.audio[s0 - self.base: s1 - self.base]
        x = torch.from_numpy(np.ascontiguousarray(a)).to(self.m.device)[None]
        with torch.no_grad():
            feats, _ = pre(input_signal=x, length=torch.tensor([x.shape[1]], device=self.m.device))
        feats = feats[:, :, skip: skip + (f1 - f0)]
        if feats.shape[2] < f1 - f0:  # the very end of a session
            pad = torch.full((1, feats.shape[1], f1 - f0 - feats.shape[2]), self.m.negative_init_val,
                             device=feats.device, dtype=feats.dtype)
            feats = torch.cat([feats, pad], dim=2)
        return feats

    def _step(self, end, right, final_feat=None):
        left = min(self.left, self.stt)
        f0, f1 = self.stt - left, end + right
        feats = self._features(f0, f1, final_feat)
        n = f1 - f0
        if final_feat is not None:
            n = max(0, min(n, final_feat - f0))
        chunk = feats.transpose(1, 2).to(self.dtype)
        with torch.no_grad(), self._dtype():
            self.state, self.preds = self.m.forward_streaming_step(
                processed_signal=chunk,
                processed_signal_length=torch.tensor([n], device=self.m.device),
                streaming_state=self.state,
                total_preds=self.preds,
                left_offset=left,
                right_offset=right,
            )
        self.stt = end
        new = self.preds[0, self.frames_out:].float().cpu().numpy()
        self.frames_out = self.preds.shape[1]
        # Drop audio no later chunk can need.
        keep_from = max(0, (self.stt - self.left - 2) * HOP)
        if keep_from > self.base:
            self.audio = self.audio[keep_from - self.base:]
            self.base = keep_from
        return [[round(float(v), 3) for v in row] for row in new]


# --------------------------------------------------------------------- server

def pick_device():
    if "--device" in sys.argv:
        return sys.argv[sys.argv.index("--device") + 1]
    return "mps" if torch.backends.mps.is_available() else "cpu"


def convert(src, dst):
    from safetensors.torch import load_file, save_file

    state = load_file(src)
    out = {k: (v.half() if v.is_floating_point() and not k.startswith("preprocessor.") else v)
           for k, v in state.items()}
    tmp = dst + ".tmp"
    save_file(out, tmp)
    os.replace(tmp, dst)
    print(f"converted {len(out)} tensors", flush=True)


def check(model_dir):
    t = time.time()
    device = pick_device()
    model = load_model(model_dir, device, True)
    d = StreamingDiarizer(model, True)
    d.push(np.zeros(SAMPLE_RATE * 2, dtype="<i2").tobytes())
    d.flush()
    print(f"ok on {device} in {time.time() - t:.1f}s", flush=True)


def main():
    if sys.argv[1] == "convert":
        return convert(sys.argv[2], sys.argv[3])
    if sys.argv[1] == "check":
        return check(sys.argv[2])
    from aiohttp import WSMsgType, web

    parent, port, model_dir = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
    half = "--fp32" not in sys.argv
    device = pick_device()
    torch.set_num_threads(2)

    def watch():
        while os.getppid() == parent:
            time.sleep(1)
        os._exit(0)

    threading.Thread(target=watch, daemon=True).start()

    state = {"model": None, "busy": False, "error": None}
    worker = ThreadPoolExecutor(max_workers=1)

    def load():
        try:
            t = time.time()
            model = load_model(model_dir, device, half)
            d = StreamingDiarizer(model, half)
            d.push(np.zeros(SAMPLE_RATE * 2, dtype="<i2").tobytes())  # compile kernels now
            d.flush()
            state["model"] = model
            print(f"ready on {device} ({'fp16' if half else 'fp32'}) in {time.time() - t:.1f}s", flush=True)
        except Exception as e:  # reported through /health
            state["error"] = f"{type(e).__name__}: {e}"
            print(f"load failed: {state['error']}", flush=True)

    async def health(_):
        if state["error"]:
            return web.json_response({"status": "error", "detail": state["error"]}, status=500)
        return web.json_response({"status": "ok" if state["model"] is not None else "starting",
                                  "device": device, "precision": "fp16" if half else "fp32"})

    async def stream(request):
        if state["model"] is None:
            return web.json_response({"error": "starting"}, status=503)
        if state["busy"]:
            return web.json_response({"error": "busy"}, status=409)
        state["busy"] = True
        ws = web.WebSocketResponse(max_msg_size=8 * 1024 * 1024, heartbeat=20)
        await ws.prepare(request)
        loop = asyncio.get_running_loop()
        diar = StreamingDiarizer(state["model"], half)
        pending = bytearray()
        lock = asyncio.Lock()

        async def run(fn, *args):
            async with lock:
                start = diar.frames_out
                rows = await loop.run_in_executor(worker, fn, *args)
                if rows and not ws.closed:
                    await ws.send_str(json.dumps({"type": "frames", "start": start, "probs": rows}))

        try:
            await ws.send_str(json.dumps({"type": "ready"}))
            async for msg in ws:
                if msg.type == WSMsgType.BINARY:
                    pending += msg.data
                    if len(pending) % 2:  # keep whole samples
                        chunk, pending = bytes(pending[:-1]), bytearray(pending[-1:])
                    else:
                        chunk, pending = bytes(pending), bytearray()
                    # Steps run one at a time; audio sent meanwhile waits in
                    # the socket and is taken by the next push.
                    await run(diar.push, chunk)
                elif msg.type == WSMsgType.TEXT:
                    if json.loads(msg.data).get("type") == "flush":
                        await run(diar.flush)
                        await ws.send_str(json.dumps({"type": "done"}))
                elif msg.type == WSMsgType.ERROR:
                    break
        finally:
            state["busy"] = False
        return ws

    app = web.Application()
    app.router.add_get("/health", health)
    app.router.add_get("/stream", stream)
    threading.Thread(target=load, daemon=True).start()
    web.run_app(app, host="127.0.0.1", port=port, access_log=None, print=None, handle_signals=True)


if __name__ == "__main__":
    main()
