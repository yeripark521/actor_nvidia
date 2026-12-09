#include <cstdio>
int main(){int n=0;cudaError_t e=cudaGetDeviceCount(&n);printf("count=%d %s\n",n,cudaGetErrorString(e));
void*p;e=cudaMalloc(&p,64);printf("malloc: %s\n",cudaGetErrorString(e));
cudaDeviceProp pr;cudaGetDeviceProperties(&pr,0);printf("%s sm_%d%d SMs=%d L2=%dKB\n",pr.name,pr.major,pr.minor,pr.multiProcessorCount,pr.l2CacheSize/1024);return e!=cudaSuccess;}
