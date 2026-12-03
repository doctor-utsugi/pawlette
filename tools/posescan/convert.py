"""Builds the photo pose and hand scanners' models: MediaPipe's BlazePose and hand
landmarker (Apache 2.0), detectors and landmark models, as ONNX for tract (native/src/pose_scan.rs).

    uv venv -p 3.12 venv && VIRTUAL_ENV=venv uv pip install tensorflow-cpu tf2onnx onnx
    venv/bin/python tools/posescan/convert.py

Writes pose3d/scan/detector.onnx, landmarks.onnx, hand_detector.onnx and hand_landmarks.onnx. The detector's sparse
weights (DENSIFY), which tf2onnx cannot read, come dense from TFLite's interpreter.
"""

import io, os, sys, urllib.request, zipfile
import numpy as np
import onnx
import tensorflow as tf
from onnx import TensorProto, helper, numpy_helper, utils

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "pose3d", "scan")
DETECTOR = "https://storage.googleapis.com/mediapipe-assets/pose_detection.tflite"
LANDMARKS = "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_full/float16/latest/pose_landmarker_full.task"
HANDS = "https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task"


def fetch(url):
    with urllib.request.urlopen(url) as r:
        return r.read()


def dense_weights(path):
    """Each DENSIFY's sparse input buffer -> the dense tensor it makes."""
    from tf2onnx.tflite.Model import Model
    m = Model.GetRootAsModel(open(path, "rb").read(), 0)
    g = m.Subgraphs(0)
    it = tf.lite.Interpreter(path, experimental_preserve_all_tensors=True,
                             experimental_op_resolver_type=tf.lite.experimental.OpResolverType.BUILTIN_WITHOUT_DEFAULT_DELEGATES)
    it.allocate_tensors()
    inp = it.get_input_details()[0]
    it.set_tensor(inp["index"], np.zeros(inp["shape"], np.float32))
    it.invoke()
    out = {}
    for i in range(g.OperatorsLength()):
        op = g.Operators(i)
        code = m.OperatorCodes(op.OpcodeIndex())
        if max(code.BuiltinCode(), code.DeprecatedBuiltinCode()) == 124:  # DENSIFY
            t = g.Tensors(op.Inputs(0))
            out[m.Buffers(t.Buffer()).DataAsNumpy().tobytes()] = it.get_tensor(op.Outputs(0))
    return out


def to_onnx(path, dense):
    from tf2onnx import tflite_utils, tfonnx, optimizer
    make = tflite_utils.tensor_util.MakeNdarray

    class Util:
        @staticmethod
        def MakeNdarray(t):
            return dense[t.tensor_content] if t.tensor_content in dense else make(t)

    tflite_utils.tensor_util = Util
    g = tfonnx.process_tf_graph(None, tflite_path=path, opset=13)
    for n in g.get_nodes():
        if n.type == "TFL_DENSIFY":  # its input is already dense
            n.type = "Identity"
    return optimizer.optimize_graph(g).make_model("blazepose")


def half(m):
    """Constants lifted to initializers; the large float ones stored as float16 behind a Cast."""
    g = m.graph
    for n in list(g.node):
        if n.op_type == "Constant" and n.attribute[0].name == "value":
            t = n.attribute[0].t
            t.name = n.output[0]
            g.initializer.append(t)
            g.node.remove(n)
    used = {i for n in g.node for i in n.input}
    casts = []
    for t in list(g.initializer):
        if t.name not in used:
            g.initializer.remove(t)
            continue
        a = numpy_helper.to_array(t)
        if a.dtype == np.float32 and a.size >= 256:
            g.initializer.remove(t)
            g.initializer.append(numpy_helper.from_array(a.astype(np.float16), t.name + "_h"))
            casts.append(helper.make_node("Cast", [t.name + "_h"], [t.name], to=TensorProto.FLOAT))
    for n in reversed(casts):
        g.node.insert(0, n)
    onnx.checker.check_model(m)
    return m


def main():
    os.makedirs(OUT, exist_ok=True)
    tmp = os.path.join(OUT, "tmp")
    os.makedirs(tmp, exist_ok=True)
    det = os.path.join(tmp, "detector.tflite")
    open(det, "wb").write(fetch(DETECTOR))
    lm = os.path.join(tmp, "landmarks.tflite")
    open(lm, "wb").write(zipfile.ZipFile(io.BytesIO(fetch(LANDMARKS))).read("pose_landmarks_detector.tflite"))

    onnx.save(half(to_onnx(det, dense_weights(det))), os.path.join(OUT, "detector.onnx"))
    full = os.path.join(tmp, "landmarks_full.onnx")
    onnx.save(to_onnx(lm, {}), full)
    cut = os.path.join(tmp, "landmarks_cut.onnx")
    # the 39 points in the crop, the person-present score and the 39 in metres
    utils.extract_model(full, cut, ["input_1"], ["Identity", "Identity_1", "Identity_4"])
    onnx.save(half(onnx.load(cut)), os.path.join(OUT, "landmarks.onnx"))
    hands = zipfile.ZipFile(io.BytesIO(fetch(HANDS)))
    for inside, name in (("hand_detector.tflite", "hand_detector.onnx"), ("hand_landmarks_detector.tflite", "hand_landmarks.onnx")):
        src = os.path.join(tmp, inside)
        open(src, "wb").write(hands.read(inside))
        onnx.save(half(to_onnx(src, dense_weights(src))), os.path.join(OUT, name))
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)
    for f in ("detector.onnx", "landmarks.onnx", "hand_detector.onnx", "hand_landmarks.onnx"):
        print(f, os.path.getsize(os.path.join(OUT, f)))


if __name__ == "__main__":
    sys.exit(main())
