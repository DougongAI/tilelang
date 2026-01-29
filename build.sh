
cmake -B build -S . \
  -DTVM_SOURCE=/root/dougong/tvm \
  -DTVM_BUILD_FROM_SOURCE=FALSE \
  -DTVM_BUILD_DIR=/root/dougong/tvm/build \
  -DCMAKE_BUILD_TYPE=Release

echo ""
echo "=========================================="
echo "编译 TileLang"
echo "=========================================="
cmake --build build -j$(nproc)

echo ""
echo "=========================================="
echo "验证 TileLang"
echo "=========================================="
# 设置库路径
export LD_LIBRARY_PATH=/root/dougong/tilelang/build/tvm:/root/dougong/tilelang/build/lib:$LD_LIBRARY_PATH

python3 -c "import tilelang; print(f'✓ TileLang 版本: {tilelang.__version__ if hasattr(tilelang, \"__version__\") else \"未知\"}')" || {
    echo "⚠ 警告: TileLang 导入失败，但编译已完成"
    echo "  库文件位置: /root/dougong/tilelang/build/lib/"
}
