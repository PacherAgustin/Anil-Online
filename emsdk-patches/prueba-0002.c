// Prueba de emsdk-patches/0002-aviso-entre-hilos.patch (la corre el CI cada vez que compila el motor).
// Un hilo («el juego») le pide cosas al principal («la página») sin parar, mientras otro hilo también le manda tareas:
// es lo que hace el motor en cada cuadro. Sin el arreglo se cae o se cuelga a los pocos segundos.
//   emcc -O3 -pthread -sPROXY_TO_PTHREAD -sEXIT_RUNTIME -sPTHREAD_POOL_SIZE=2 prueba-0002.c -o prueba.js && node prueba.js
#include <emscripten.h>
#include <emscripten/proxying.h>
#include <emscripten/threading.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>

#define SEGUNDOS 8

static _Atomic int pendientes, fin;
static volatile int hechas;

static void pedido(void* arg) { hechas++; }

static void otra_tarea(void* arg) {
  for (volatile int i = 0; i < 300; i++) {}
  pendientes--;
}

static void* otro_hilo(void* arg) {
  em_proxying_queue* q = emscripten_proxy_get_system_queue();
  while (!fin) {
    if (pendientes >= 4) continue;
    pendientes++;
    emscripten_proxy_async(q, emscripten_main_runtime_thread_id(), otra_tarea, NULL);
  }
  return NULL;
}

// Vuelve a usar la pila donde estaba el pedido
static __attribute__((noinline)) void ensuciar_pila(void) {
  volatile unsigned basura[256];
  for (int i = 0; i < 256; i++) basura[i] = 0xAAAAAAAA;
}

int main(void) {
  pthread_t hilo;
  pthread_create(&hilo, NULL, otro_hilo, NULL);
  em_proxying_queue* q = emscripten_proxy_get_system_queue();
  double hasta = emscripten_get_now() + SEGUNDOS * 1000;
  int n = 0;
  while (emscripten_get_now() < hasta) {
    emscripten_proxy_sync(q, emscripten_main_runtime_thread_id(), pedido, NULL);
    ensuciar_pila();
    n++;
  }
  fin = 1;
  pthread_join(hilo, NULL);
  printf("%d pedidos, %d atendidos\n", n, hechas);
  return n == hechas ? 0 : 1;
}
