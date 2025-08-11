#!/bin/bash
set -e

# 配置
NEON_USER="neonadmin"
NEON_PASS="your_passward_neonpass123"
NEON_DB="neondb"

# 0. 解决 apt 锁冲突
echo "[0/5] 解决 apt 锁冲突..."
sudo systemctl stop unattended-upgrades
sudo killall apt-get || true
sudo rm -f /var/lib/apt/lists/lock
sudo rm -f /var/lib/dpkg/lock*

# 1. 仅安装必要组件（避免重新安装 Docker）
echo "[1/5] 安装必要组件..."
sudo apt update
# 仅安装缺失的软件包，不重新安装 Docker
sudo apt install -y git
# 确保 docker-compose 可用
if ! command -v docker-compose &> /dev/null; then
    sudo apt install -y docker-compose
fi

# 2. 克隆 Neon 源码
echo "[2/5] 克隆 Neon 自托管仓库..."
if [ ! -d "neon" ]; then
    git clone https://github.com/neondatabase/neon.git
fi
cd neon

# 3. 解决 containerd 冲突（不重新安装 Docker）
echo "[3/5] 解决 containerd 冲突..."
# 检查并移除冲突的 containerd 包
if dpkg -l | grep -q '^ii.*containerd\s'; then
    echo "移除冲突的 containerd 包..."
    sudo apt remove -y containerd
fi

# 4. 启动 Neon 服务（使用正确的 docker-compose 路径）
echo "[4/5] 启动 Neon (PostgreSQL included)..."
# 使用正确的 docker-compose 文件路径
sudo docker-compose -f docker-compose/docker-compose.yml up -d

# 5. 初始化 PostgreSQL 用户 & 数据库
echo "[5/5] 初始化 PostgreSQL 用户和数据库..."
# 增加等待时间并添加重试机制
for i in {1..10}; do
    if sudo docker exec neon_postgres psql -U postgres -c "SELECT 1;" >/dev/null 2>&1; then
        echo "PostgreSQL 已就绪"
        break
    fi
    echo "等待 PostgreSQL 准备就绪 ($i/10)..."
    sleep 5
done

sudo docker exec neon_postgres psql -U postgres -c "CREATE USER ${NEON_USER} WITH PASSWORD '${NEON_PASS}';"
sudo docker exec neon_postgres psql -U postgres -c "CREATE DATABASE ${NEON_DB} OWNER ${NEON_USER};"
sudo docker exec neon_postgres psql -U postgres -c "GRANT ALL PRIVILEGES ON DATABASE ${NEON_DB} TO ${NEON_USER};"

echo "✅ Neon 自托管部署完成！"
echo "PostgreSQL 连接信息："
echo "  Host: 127.0.0.1"
echo "  Port: 5432"
echo "  Database: ${NEON_DB}"
echo "  User: ${NEON_USER}"
echo "  Password: ${NEON_PASS}"
echo ""
echo "你可以用 psql 或任何 PG 客户端连接，比如："
echo "  psql -h 127.0.0.1 -p 5432 -U ${NEON_USER} ${NEON_DB}"
