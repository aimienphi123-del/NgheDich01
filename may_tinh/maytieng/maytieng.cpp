// MÁY TIẾNG (Windows): chương trình nhỏ đi kèm Nghe Dịch 01 bản máy tính.
//   maytieng thumay <pid>  thu tiếng đang phát trong máy, TRỪ cây tiến trình <pid> (giọng lồng tiếng của app không bị nghe lại)
//   maytieng thumic <pid>  thu micro mặc định
//       → ra stdout: PCM 16 kHz, 16 bit, 1 kênh, đều giờ (máy im thì ra số 0)
//   maytieng giong <pid>  giọng đọc có sẵn của Windows, từng dòng: "ds" → "v|tên|tiếng"… rồi "xong"; "<tên b64>|<câu b64>|<tốc độ>" → "w|<wav b64>" hoặc "l|<lỗi>"
//   maytieng lenh <pid>    đọc lệnh từng dòng: "am" | "am <0-100>" (âm lượng các app khác) | "phat" (có app khác đang ra tiếng không) | "phim" (phím phát / dừng)
//  MT1 Windows cũ hơn 10 bản 2004 không loại được tiến trình → thu cả loa   MT2 đổi tai nghe / loa giữa chừng → mở lại
//  MT3 app cha tắt → tự thoát
#ifndef UNICODE
#define UNICODE
#endif
#define NOMINMAX
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <tlhelp32.h>
#include <wrl/implements.h>
#include <wrl/client.h>
#include <io.h>
#include <fcntl.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <map>
#include <set>
#include <string>
#include <vector>
#include <wincrypt.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.SpeechSynthesis.h>
#include <winrt/Windows.Storage.Streams.h>
using Microsoft::WRL::ComPtr;

// Khai báo của Windows 10 bản 2004 (viết lại để không phụ thuộc bản SDK).
namespace pl {
enum LoaiKich { MAC_DINH = 0, PROCESS_LOOPBACK = 1 };
enum CheDo { GOM = 0, LOAI = 1 };
struct ThamSoLoop { DWORD pid; CheDo che; };
struct ThamSo { LoaiKich loai; ThamSoLoop loop; };
}
static const wchar_t* kThietBiLoop = L"VAD\\Process_Loopback";

class Xong : public Microsoft::WRL::RuntimeClass<Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>, Microsoft::WRL::FtmBase, IActivateAudioInterfaceCompletionHandler> {
 public:
  HANDLE ev = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  HRESULT kq = E_FAIL;
  ComPtr<IAudioClient> c;
  STDMETHOD(ActivateCompleted)(IActivateAudioInterfaceAsyncOperation* op) override {
    ComPtr<IUnknown> u;
    HRESULT h = E_FAIL;
    if (SUCCEEDED(op->GetActivateResult(&h, &u)) && SUCCEEDED(h) && u) kq = u.As(&c); else kq = h;
    SetEvent(ev);
    return S_OK;
  }
};

static ComPtr<IAudioClient> MoLoopTruCha(DWORD pid) {
  pl::ThamSo t{pl::PROCESS_LOOPBACK, {pid, pl::LOAI}};
  PROPVARIANT v{};
  v.vt = VT_BLOB;
  v.blob.cbSize = sizeof(t);
  v.blob.pBlobData = reinterpret_cast<BYTE*>(&t);
  auto x = Microsoft::WRL::Make<Xong>();
  ComPtr<IActivateAudioInterfaceAsyncOperation> op;
  if (FAILED(ActivateAudioInterfaceAsync(kThietBiLoop, __uuidof(IAudioClient), &v, x.Get(), &op))) return nullptr;
  if (WaitForSingleObject(x->ev, 4000) != WAIT_OBJECT_0 || FAILED(x->kq)) return nullptr;
  return x->c;
}

static ComPtr<IMMDevice> ThietBi(EDataFlow d) {
  ComPtr<IMMDeviceEnumerator> e;
  ComPtr<IMMDevice> t;
  if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&e)))) e->GetDefaultAudioEndpoint(d, d == eRender ? eMultimedia : eCommunications, &t);
  return t;
}

static bool ChaCon(HANDLE cha) { return !cha || WaitForSingleObject(cha, 0) == WAIT_TIMEOUT; }

static int Thu(bool trongMay, DWORD pid) {
  _setmode(_fileno(stdout), _O_BINARY);
  HANDLE cha = OpenProcess(SYNCHRONIZE, FALSE, pid);
  WAVEFORMATEX f{};
  f.wFormatTag = WAVE_FORMAT_PCM; f.nChannels = 1; f.nSamplesPerSec = 16000; f.wBitsPerSample = 16; f.nBlockAlign = 2; f.nAvgBytesPerSec = 32000;
  LARGE_INTEGER tan, bd, nay;
  QueryPerformanceFrequency(&tan);
  QueryPerformanceCounter(&bd);
  long long daRa = 0;
  std::vector<short> im(1600, 0);
  while (ChaCon(cha)) {
    ComPtr<IAudioClient> c;
    DWORD co = AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
    if (trongMay) {
      c = MoLoopTruCha(pid);
      if (c && FAILED(c->Initialize(AUDCLNT_SHAREMODE_SHARED, co | AUDCLNT_STREAMFLAGS_LOOPBACK, 2000000, 0, &f, nullptr))) c.Reset();
      if (!c) {
        std::fprintf(stderr, "loopback ca loa\n");
        if (auto t = ThietBi(eRender)) t->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(c.GetAddressOf()));
        if (c && FAILED(c->Initialize(AUDCLNT_SHAREMODE_SHARED, co | AUDCLNT_STREAMFLAGS_LOOPBACK, 2000000, 0, &f, nullptr))) c.Reset();
      }
    } else {
      if (auto t = ThietBi(eCapture)) t->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(c.GetAddressOf()));
      if (c && FAILED(c->Initialize(AUDCLNT_SHAREMODE_SHARED, co, 2000000, 0, &f, nullptr))) c.Reset();
    }
    ComPtr<IAudioCaptureClient> cc;
    if (c && FAILED(c->GetService(IID_PPV_ARGS(&cc)))) c.Reset();
    if (c) c->Start();
    bool hong = !c;
    ULONGLONG moLai = GetTickCount64() + 1500;
    while (ChaCon(cha)) {
      if (hong && GetTickCount64() > moLai) break;
      Sleep(20);
      if (!hong) {
        UINT32 n = 0;
        HRESULT h;
        while (SUCCEEDED(h = cc->GetNextPacketSize(&n)) && n > 0) {
          BYTE* b = nullptr; UINT32 k = 0; DWORD flg = 0;
          if (FAILED(h = cc->GetBuffer(&b, &k, &flg, nullptr, nullptr))) break;
          if (flg & AUDCLNT_BUFFERFLAGS_SILENT) { std::vector<short> z(k, 0); fwrite(z.data(), 2, k, stdout); } else fwrite(b, 2, k, stdout);
          daRa += k;
          cc->ReleaseBuffer(k);
        }
        if (FAILED(h)) { hong = true; moLai = GetTickCount64() + 300; }
      }
      QueryPerformanceCounter(&nay);                       // máy im → không có gói nào → bù số 0 cho đủ giờ
      long long can = (nay.QuadPart - bd.QuadPart) * 16000 / tan.QuadPart;
      if (daRa > can + 16000) daRa = can;                  // đồng hồ lệch: theo giờ thật
      while (can - daRa > 4800) { fwrite(im.data(), 2, im.size(), stdout); daRa += static_cast<long long>(im.size()); }
      if (fflush(stdout) != 0) return 0;
    }
    if (c) c->Stop();
  }
  return 0;
}

/// Tiến trình cha + mọi tiến trình con cháu.
static std::set<DWORD> Cay(DWORD goc) {
  std::multimap<DWORD, DWORD> con;
  HANDLE s = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  PROCESSENTRY32W e{sizeof(e)};
  if (Process32FirstW(s, &e)) do con.emplace(e.th32ParentProcessID, e.th32ProcessID); while (Process32NextW(s, &e));
  CloseHandle(s);
  std::set<DWORD> kq{goc};
  std::vector<DWORD> cho{goc};
  while (!cho.empty()) {
    DWORD p = cho.back(); cho.pop_back();
    auto r = con.equal_range(p);
    for (auto i = r.first; i != r.second; ++i) if (kq.insert(i->second).second) cho.push_back(i->second);
  }
  return kq;
}

template <class F> static void MoiPhien(DWORD pid, F viec) {
  auto minh = Cay(pid);
  auto t = ThietBi(eRender);
  ComPtr<IAudioSessionManager2> m;
  ComPtr<IAudioSessionEnumerator> ds;
  if (!t || FAILED(t->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(m.GetAddressOf()))) || FAILED(m->GetSessionEnumerator(&ds))) return;
  int n = 0;
  ds->GetCount(&n);
  for (int i = 0; i < n; i++) {
    ComPtr<IAudioSessionControl> a;
    ComPtr<IAudioSessionControl2> b;
    DWORD p = 0;
    if (FAILED(ds->GetSession(i, &a)) || FAILED(a.As(&b)) || b->IsSystemSoundsSession() == S_OK) continue;
    b->GetProcessId(&p);
    if (minh.count(p)) continue;
    viec(a.Get());
  }
}

static int Lenh(DWORD pid) {
  std::string d;
  while (std::getline(std::cin, d)) {
    while (!d.empty() && (d.back() == '\r' || d.back() == ' ')) d.pop_back();
    if (d == "am") {
      float to = -1;
      MoiPhien(pid, [&](IAudioSessionControl* a) { ComPtr<ISimpleAudioVolume> v; float x = 1; AudioSessionState st{}; a->GetState(&st); if (st == AudioSessionStateActive && SUCCEEDED(a->QueryInterface(IID_PPV_ARGS(&v))) && SUCCEEDED(v->GetMasterVolume(&x))) to = std::max(to, x); });
      std::cout << static_cast<int>((to < 0 ? 1.0f : to) * 100 + 0.5f) << "\n";
    } else if (d.rfind("am ", 0) == 0) {
      float x = std::min(100, std::max(0, std::atoi(d.c_str() + 3))) / 100.0f;
      MoiPhien(pid, [&](IAudioSessionControl* a) { ComPtr<ISimpleAudioVolume> v; if (SUCCEEDED(a->QueryInterface(IID_PPV_ARGS(&v)))) v->SetMasterVolume(x, nullptr); });
      std::cout << "ok\n";
    } else if (d == "phat") {
      bool co = false;
      MoiPhien(pid, [&](IAudioSessionControl* a) { ComPtr<IAudioMeterInformation> m; float x = 0; if (SUCCEEDED(a->QueryInterface(IID_PPV_ARGS(&m))) && SUCCEEDED(m->GetPeakValue(&x)) && x > 0.0005f) co = true; });
      std::cout << (co ? "1\n" : "0\n");
    } else if (d == "phim") {
      INPUT i[2]{};
      i[0].type = i[1].type = INPUT_KEYBOARD;
      i[0].ki.wVk = i[1].ki.wVk = VK_MEDIA_PLAY_PAUSE;
      i[1].ki.dwFlags = KEYEVENTF_KEYUP;
      SendInput(2, i, sizeof(INPUT));
      std::cout << "ok\n";
    } else std::cout << "?\n";
    std::cout.flush();
  }
  return 0;
}

static std::string Ra64(const std::vector<uint8_t>& b) {
  DWORD k = 0;
  if (b.empty() || !CryptBinaryToStringA(b.data(), static_cast<DWORD>(b.size()), CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF, nullptr, &k)) return "";
  std::string s(k, 0);
  CryptBinaryToStringA(b.data(), static_cast<DWORD>(b.size()), CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF, s.data(), &k);
  s.resize(k);
  return s;
}
static winrt::hstring Tu64(const std::string& s) {
  DWORD k = 0;
  if (!CryptStringToBinaryA(s.c_str(), 0, CRYPT_STRING_BASE64, nullptr, &k, nullptr, nullptr)) return L"";
  std::string b(k, 0);
  CryptStringToBinaryA(s.c_str(), 0, CRYPT_STRING_BASE64, reinterpret_cast<BYTE*>(b.data()), &k, nullptr, nullptr);
  b.resize(k);
  return winrt::to_hstring(b);
}

static int Giong() {
  using namespace winrt::Windows::Media::SpeechSynthesis;
  using namespace winrt::Windows::Storage::Streams;
  SpeechSynthesizer tong{nullptr};
  std::string d;
  while (std::getline(std::cin, d)) {
    while (!d.empty() && d.back() == '\r') d.pop_back();
    try {
      if (!tong) tong = SpeechSynthesizer();
      if (d == "ds") {
        for (auto const& v : SpeechSynthesizer::AllVoices()) std::cout << "v|" << winrt::to_string(v.DisplayName()) << "|" << winrt::to_string(v.Language()) << "\n";
        std::cout << "xong\n";
      } else {
        auto i = d.find('|'), j = d.rfind('|');
        if (i == std::string::npos || i == j) { std::cout << "l|sai lenh\n"; std::cout.flush(); continue; }
        auto ten = Tu64(d.substr(0, i));
        for (auto const& v : SpeechSynthesizer::AllVoices()) if (v.DisplayName() == ten) tong.Voice(v);
        tong.Options().SpeakingRate(std::min(3.0, std::max(0.5, std::strtod(d.c_str() + j + 1, nullptr))));
        auto s = tong.SynthesizeTextToStreamAsync(Tu64(d.substr(i + 1, j - i - 1))).get();
        auto k = static_cast<uint32_t>(s.Size());
        DataReader r(s.GetInputStreamAt(0));
        r.LoadAsync(k).get();
        std::vector<uint8_t> b(k);
        r.ReadBytes(b);
        std::cout << "w|" << Ra64(b) << "\n";
      }
    } catch (winrt::hresult_error const& e) {
      std::cout << "l|" << std::hex << static_cast<uint32_t>(e.code()) << std::dec << "\n";
    }
    std::cout.flush();
  }
  return 0;
}

int main(int n, char** a) {
  if (n < 3) return 2;
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) return 3;
  DWORD pid = static_cast<DWORD>(std::strtoul(a[2], nullptr, 10));
  std::string v = a[1];
  if (v == "thumay") return Thu(true, pid);
  if (v == "thumic") return Thu(false, pid);
  if (v == "lenh") return Lenh(pid);
  if (v == "giong") { SetConsoleOutputCP(CP_UTF8); return Giong(); }
  return 2;
}
