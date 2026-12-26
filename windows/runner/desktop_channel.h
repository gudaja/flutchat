#ifndef RUNNER_DESKTOP_CHANNEL_H_
#define RUNNER_DESKTOP_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <windows.h>

#include <memory>

// Kanał `flutchat/desktop` (lib/src/desktop/desktop_channel.dart) w Windows: menu ikony przy
// zegarze. `nativeapi` otwiera je z oknem „tylko do komunikatów” jako właścicielem, którego
// Windows nie potrafi uaktywnić: menu znika od razu, gdy okno aplikacji jest aktywne, a w
// pozostałych przypadkach nie zamyka się po Esc ani po kliknięciu obok.
class DesktopChannel {
 public:
  // |window| dostaje komunikat, po którym trzeba wywołać HandleMessage.
  DesktopChannel(flutter::BinaryMessenger* messenger, HWND window);
  ~DesktopChannel();

  DesktopChannel(const DesktopChannel&) = delete;
  DesktopChannel& operator=(const DesktopChannel&) = delete;

  // Prawda, gdy komunikat był dla tego kanału. Pokazane menu blokuje do wyboru pozycji
  // (komunikaty okien i silnika są w tym czasie obsługiwane).
  static bool HandleMessage(std::unique_ptr<DesktopChannel>& channel,
                            UINT message);

 private:
  using Result = flutter::MethodResult<flutter::EncodableValue>;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWND window_;
  HWND owner_ = nullptr;
  HMENU menu_ = nullptr;
  std::unique_ptr<Result> result_;
};

#endif  // RUNNER_DESKTOP_CHANNEL_H_
