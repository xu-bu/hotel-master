"""把邻居店招、小广告上的假字抹掉：框里的像素用四周的颜色补上。只用在酒店自己以外的小块地方。
用法（借用 mflux 自带的 cv2）：~/.local/share/uv/tools/mflux/bin/python art/clean_text.py 图片 x0,y0,x1,y1 [更多框]
"""
import sys

import cv2
import numpy as np

img = cv2.imread(sys.argv[1])
mask = np.zeros(img.shape[:2], np.uint8)
for box in sys.argv[2:]:
    x0, y0, x1, y1 = map(int, box.split(","))
    mask[y0:y1, x0:x1] = 255
cv2.imwrite(sys.argv[1], cv2.inpaint(img, mask, 3, cv2.INPAINT_TELEA))
