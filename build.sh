cd /home/lisha.guo/projects/dougong/tilelang/build
rm -rf *
cmake .. \
  -DTVM_ROOT=/home/lisha.guo/projects/dougong/tvm \
  -DUSE_PREBUILT_TVM=ON \
  -DUSE_CUDA=/usr/local/cuda-11.8 \
  -DCMAKE_BUILD_TYPE=Release \
  -DUSE_Z3=OFF
make -j16