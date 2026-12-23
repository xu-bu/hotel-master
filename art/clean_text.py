"""把邻居店招、小广告上的假字抹掉：框里的像素用四周的颜色补上。只用在酒店自己以外的小块地方。
用法（借用 mflux 自带的 cv2）：~/.local/share/uv/tools/mflux/bin/python art/clean_text.py 图片 x0,y0,x1,y1 [更多框]
框前面加 --ink：只补框里的笔画，不动底色，适合画上、器材上的字，框可以画大一点
"""
import sys

import cv2
import numpy as np

args = sys.argv[1:]
ink = "--ink" in args
args = [a for a in args if a != "--ink"]
img = cv2.imread(args[0])
mask = np.zeros(img.shape[:2], np.uint8)
for box in args[1:]:
    x0, y0, x1, y1 = map(int, box.split(","))
    if ink:
        gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
        diff = cv2.absdiff(gray, cv2.medianBlur(gray, 21))
        strokes = cv2.dilate((diff > 10).astype(np.uint8) * 255, np.ones((3, 3), np.uint8))
        mask[y0:y1, x0:x1] = strokes[y0:y1, x0:x1]
    else:
        mask[y0:y1, x0:x1] = 255
cv2.imwrite(args[0], cv2.inpaint(img, mask, 3, cv2.INPAINT_TELEA))
