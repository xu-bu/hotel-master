#!/bin/zsh
# 全套测试，各部分同时跑，大约一到两分钟。不开窗口。每做完一个功能跑一次；GitHub Actions 只跑最基本的两项。
# zsh tools/test_all.sh [输出目录]    日志和截图都放在输出目录里，不填就放临时目录
# 截图那一项只能在 Mac 上跑。
cd "${0:A:h}/.." || exit 1
out=${1:-$(mktemp -d)}
mkdir -p "$out/shots" || exit 1
out=${out:A}
rm -f "$out"/{boot,rules,shots,ui0,ui1,ui2,company0,company1,company2}.log(N)

go() {  # 日志名 参数…
	local log=$1
	shift
	timeout 170 godot --headless --path . "$@" > "$out/$log.log" 2>&1 &
}

go boot -s tests/boot_test.gd
go rules -s tests/run_tests.gd
go shots -s tools/background.gd -- tools/shots.gd "$out/shots"
for i in 0 1 2; do
	go ui$i --fixed-fps 60 -s tests/ui_tests.gd -- $i
	go company$i --fixed-fps 60 -s tests/company_tests.gd -- $i
done
wait

# 脚本读不进来、中途停掉时 godot 也可能返回 0，所以要看到结尾那句才算通过
bad=0
for log in boot rules ui{0,1,2} company{0,1,2} shots; do
	want="失败 0 项"
	[[ $log == shots ]] && want="问题 0 个"
	if grep -q "$want" "$out/$log.log" && ! grep -q "^失败  \|SCRIPT ERROR" "$out/$log.log"; then
		echo "通过  $log"
	else
		bad=1
		echo "失败  $log"
		grep -A2 "^失败  \|SCRIPT ERROR\|问题\|不对" "$out/$log.log" | head -20
	fi
done
echo "日志和截图：$out"
exit $bad
