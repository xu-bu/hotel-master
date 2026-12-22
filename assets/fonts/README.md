# 招牌字体

- `MaShanZheng-sign.ttf`：马善政毛笔楷书的子集，含 3,755 个常用汉字（GB2312 一级）、数字和英文字母，用来写招牌，玩家自己起的名字也用它。字表在 `sign_chars.txt`。
- 来源：https://github.com/google/fonts/tree/main/ofl/mashanzheng ，许可证 SIL OFL 1.1（`OFL.txt`），没有保留字体名，可以做子集并随游戏发布，`OFL.txt` 要一起带上。

要加字时，先把字加进 `sign_chars.txt`，再重新生成（先从上面的地址下载 `MaShanZheng-Regular.ttf`，`pip install fonttools`）：

```bash
pyftsubset MaShanZheng-Regular.ttf --text-file=assets/fonts/sign_chars.txt --output-file=assets/fonts/MaShanZheng-sign.ttf
```
