#include "desktop_channel.h"

#include <flutter/standard_method_codec.h>

#include <string>
#include <utility>
#include <variant>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

UINT ShowMenuMessage() {
  static const UINT message =
      ::RegisterWindowMessageW(L"io.github.gudaja.flutchat.trayMenu");
  return message;
}

template <typename T>
const T* Get(const EncodableMap& map, const char* key) {
  const auto it = map.find(EncodableValue(key));
  return it == map.end() ? nullptr : std::get_if<T>(&it->second);
}

// Etykieta w UTF-16; `&` w menu oznacza literę skrótu, więc zwykły znak trzeba podwoić.
std::wstring MenuLabel(const std::string& utf8) {
  const int size = static_cast<int>(utf8.size());
  const int length =
      ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), size, nullptr, 0);
  std::wstring text(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), size, text.data(), length);
  for (size_t i = 0; (i = text.find(L'&', i)) != std::wstring::npos; i += 2) {
    text.insert(i, 1, L'&');
  }
  return text;
}

HMENU BuildMenu(const EncodableList& entries) {
  const HMENU menu = ::CreatePopupMenu();
  if (!menu) return nullptr;
  for (const auto& value : entries) {
    const auto* entry = std::get_if<EncodableMap>(&value);
    if (!entry) continue;
    const auto* label = Get<std::string>(*entry, "label");
    if (!label) {
      ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    const std::wstring text = MenuLabel(*label);
    if (const auto* children = Get<EncodableList>(*entry, "entries")) {
      const HMENU submenu = BuildMenu(*children);
      if (submenu && !::AppendMenuW(menu, MF_POPUP,
                                    reinterpret_cast<UINT_PTR>(submenu),
                                    text.c_str())) {
        ::DestroyMenu(submenu);
      }
      continue;
    }
    const auto* id = Get<int32_t>(*entry, "id");
    if (!id) continue;
    MENUITEMINFOW info = {sizeof(info)};
    info.fMask = MIIM_ID | MIIM_STRING | MIIM_FTYPE | MIIM_STATE;
    info.wID = static_cast<UINT>(*id);
    info.dwTypeData = const_cast<wchar_t*>(text.c_str());
    if (const auto* checked = Get<bool>(*entry, "checked")) {
      info.fType = MFT_RADIOCHECK;
      info.fState = *checked ? MFS_CHECKED : MFS_UNCHECKED;
    }
    ::InsertMenuItemW(menu, ::GetMenuItemCount(menu), TRUE, &info);
  }
  return menu;
}

}  // namespace

DesktopChannel::DesktopChannel(flutter::BinaryMessenger* messenger, HWND window)
    : channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "flutchat/desktop",
          &flutter::StandardMethodCodec::GetInstance())),
      window_(window) {
  // Zwykłe okno najwyższego poziomu, nigdy niepokazywane: tylko takie można uaktywnić.
  owner_ = ::CreateWindowExW(WS_EX_TOOLWINDOW, L"STATIC", L"", WS_POPUP, 0, 0, 0,
                             0, nullptr, nullptr, ::GetModuleHandleW(nullptr),
                             nullptr);
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<EncodableValue>& call,
             std::unique_ptr<Result> result) {
        if (call.method_name() != "showTrayMenu") {
          result->NotImplemented();
          return;
        }
        const auto* entries =
            call.arguments() ? std::get_if<EncodableList>(call.arguments())
                             : nullptr;
        // Menu już jest otwarte albo czeka na otwarcie.
        if (!entries || !owner_ || result_) {
          result->Success(EncodableValue(0));
          return;
        }
        menu_ = BuildMenu(*entries);
        if (!menu_) {
          result->Success(EncodableValue(0));
          return;
        }
        result_ = std::move(result);
        // Nie z wnętrza wywołania kanału: menu ma własną pętlę komunikatów.
        ::PostMessageW(window_, ShowMenuMessage(), 0, 0);
      });
}

DesktopChannel::~DesktopChannel() {
  channel_->SetMethodCallHandler(nullptr);
  if (menu_) ::DestroyMenu(menu_);
  if (owner_) ::DestroyWindow(owner_);
}

bool DesktopChannel::HandleMessage(std::unique_ptr<DesktopChannel>& channel,
                                   UINT message) {
  if (message != ShowMenuMessage()) return false;
  if (!channel || !channel->menu_) return true;
  const HWND owner = channel->owner_;
  const HMENU menu = std::exchange(channel->menu_, nullptr);
  POINT cursor = {};
  ::GetCursorPos(&cursor);
  // Bez aktywnego właściciela menu nie zamknęłoby się po kliknięciu obok.
  ::SetForegroundWindow(owner);
  const BOOL picked = ::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
      cursor.x, cursor.y, 0, owner, nullptr);
  ::DestroyMenu(menu);
  // Okno mogło zostać zamknięte, gdy menu było otwarte.
  if (!channel) return true;
  // Zalecane w dokumentacji TrackPopupMenu: następne menu otworzy się poprawnie.
  ::PostMessageW(owner, WM_NULL, 0, 0);
  const auto result = std::move(channel->result_);
  if (result) result->Success(EncodableValue(static_cast<int32_t>(picked)));
  return true;
}
