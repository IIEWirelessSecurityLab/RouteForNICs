#!/bin/bash
remote="42.193.103.130"
device="wlp0s20f3"
aaa=$(ip route show | grep "default.*dev $device")

if [ -z "$aaa" ]; then
    echo "错误：未找到 $device 设备的默认路由"
    exit 1
fi

gateway_ip=$(echo "$aaa" | awk '{
    for(i=1; i<=NF; i++) {
        if($i == "via") {
            print $(i+1)
            exit
        }
    }
}')

if [ -z "$gateway_ip" ]; then
    echo "错误：无法从路由行中提取网关IP"
    echo "原始路由行: $aaa"
    exit 1
fi

echo "检测到设备 $device 的默认网关: $gateway_ip"
echo "正在更新路由配置..."

sudo ip route del default via "$gateway_ip" dev "$device" 2>/dev/null
sudo ip route add "$remote" via "$gateway_ip" dev "$device"

echo "--------------------------------"
echo "路由更新完成，当前相关路由状态:"
ip route show | grep -e "default.*$device" -e "$remote"
echo "--------------------------------"

./frpc -c ./frpc.ini
