#include <malloc.h>
#include <stdlib.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // glibc daje wątkom do 8 aren na rdzeń, a mpv przy każdym filmie tworzy nowe wątki
  // (demuxer, dekodery): kolejne areny zatrzymują zwolnioną pamięć, więc RSS rósł o ok.
  // 0,8 MB na odtworzenie (NAP-53, raport f39 p. 9). Dwie areny: bez wzrostu, odtwarzanie
  // bez zmian. Zmienna MALLOC_ARENA_MAX nadal ma pierwszeństwo (pomiary, diagnoza).
  if (getenv("MALLOC_ARENA_MAX") == nullptr) mallopt(M_ARENA_MAX, 2);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
