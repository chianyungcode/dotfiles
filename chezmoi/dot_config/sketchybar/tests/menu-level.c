#include "src/bar_manager.h"
#include <assert.h>

struct bar_manager g_bar_manager;
int g_connection;
static bool revealed;
static struct window item_window;
static uint32_t item_level, root_level, calls;

bool SLSIsMenuBarVisibleOnSpace(int cid, uint64_t sid) { return revealed; }
struct window *bar_item_get_window(struct bar_item *item, uint32_t display) { return &item_window; }
void window_set_level(struct window *w, uint32_t level) {
  if (w == &item_window) item_level = level;
  else root_level = level;
  ++calls;
}
void window_order(struct window *w, struct window *parent, int mode) {}
void windows_set_order_chain(struct window *root, struct window **items, int count) {
  assert(count == 1 && items[0] == &item_window);
}

int main(void) {
  struct bar bar = {.shown=true, .sid=1, .adid=1, .dsid=1};
  struct bar_item button = {0};
  struct bar_item *items[] = {&button};
  g_bar_manager.bar_items = items;
  g_bar_manager.bar_item_count = 1;
  g_bar_manager.position = POSITION_TOP;
  g_bar_manager.window_level = kCGBackstopMenuLevel;
  for (int i = 0; i < 10; i++) {
    revealed = false;
    bar_update_window_level(&bar);
    assert(root_level == kCGStatusWindowLevel + 1 && root_level == item_level);
    bar_update_window_level(&bar);
    assert(calls == 4*i + 2);
    revealed = true;
    bar_update_window_level(&bar);
    assert(root_level == g_bar_manager.window_level && root_level == item_level);
    assert(calls == 4*i + 4);
  }
  puts("Ten reveal/hide cycles passed for bar and button");
}
