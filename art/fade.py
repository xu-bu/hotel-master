"""房间老化图：新图和模型画的旧图叠在一起，再加污渍、积灰，整张发黄褪色。
模型画的旧墙面会有满墙裂缝，太老，所以墙面只叠五成，裂缝就淡成细纹；
家具、床和地面画得自然，下半张全用旧图的。每种风格用同样的程度，旧得一致。
用法（借用 mflux 自带的 cv2）：~/.local/share/uv/tools/mflux/bin/python art/fade.py 新图 旧图 输出 [x0,y0,x1,y1 ...]
后面的框是上半张里两张图形状不一样的东西，整块用旧图的，免得重影。框前面加 new: 就用新图的，比如挂画，不能换成另一幅。
"""
import sys

import cv2
import numpy as np

WALL = 0.5  # 墙面用几成旧图
TURN = (0.52, 0.66)  # 从画面高度的这里开始，到这里全用旧图
k = 0.85  # 污渍、发黄和褪色的程度
new, old = (cv2.imread(p).astype(np.float32) / 255 for p in sys.argv[1:3])
high, wide = new.shape[:2]
down = np.linspace(0, 1, high, dtype=np.float32)[:, None]  # 0 是最上面
share = WALL + (1 - WALL) * np.clip((down - TURN[0]) / (TURN[1] - TURN[0]), 0, 1) * np.ones((1, wide), np.float32)
for box in sys.argv[4:]:
    x0, y0, x1, y1 = map(int, box.removeprefix("new:").split(","))
    share[y0:y1, x0:x1] = 0.0 if box.startswith("new:") else 1.0
share = cv2.GaussianBlur(share, (0, 0), 5)[..., None]
img = new * (1 - share) + old * share
rng = np.random.default_rng(7)


def blotch(cells):
    """一片一片的柔和斑块，0 到 1，cells 越大斑块越小"""
    n = cv2.resize(rng.random((cells * 3 // 4, cells)).astype(np.float32), (wide, high), interpolation=cv2.INTER_CUBIC)
    return np.clip((n - n.min()) / (n.max() - n.min()), 0, 1)[..., None]


light = img.max(axis=2, keepdims=True)  # 浅色的墙、布和地面最显脏，深色的几乎不变
stain = np.clip(blotch(7) * 0.5 + blotch(23) * 0.5 - 0.42, 0, 1) * 2.4
# 墙角、家具边和缝隙旁边积灰：附近有暗的东西，浅色的地方就脏一点
near = cv2.GaussianBlur(cv2.erode(light, np.ones((9, 9))), (0, 0), 14)[..., None]
dust = np.clip(light - near, 0, 1) * (0.5 + 0.5 * blotch(31))
dirt = light * (0.13 * stain + 0.10 * down[..., None] ** 2 * blotch(41) + 0.30 * dust) * k
out = img * (1 - dirt * np.array([1.5, 1.08, 0.85], np.float32))
grey = out.mean(axis=2, keepdims=True)
out += (grey - out) * 0.24 * k  # 颜色淡两成多
out = 0.035 * k + out * (1 - 0.10 * k)  # 对比低一点，亮处不再雪白
out *= 1 - np.array([0.14, 0.04, 0.0], np.float32) * k  # 少一点蓝，就偏黄
cv2.imwrite(sys.argv[3], np.clip(out * 255, 0, 255).astype(np.uint8))
