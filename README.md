# Điều khiển động cơ bước 28BYJ-48 bằng Custom AXI4-Lite IP trên FPGA (MicroBlaze)

> **Học phần:** Thiết kế hệ thống nhúng — Bộ môn Điện tử máy tính, Học viện Kỹ thuật Mật mã  
> **Sinh viên thực hiện:** Nguyễn Trọng Thi — Mã SV: `DT070244`  
> **Phần cứng & Phần mềm:** Digilent Arty A7-35T (`xc7a35ticsg324-1L`) | Vivado & Vitis 2022.2 | Module ULN2003A (`2PH124959A`) | Động cơ bước 28BYJ-48 12V DC  
> **Giao tiếp & Địa chỉ nền:** MicroBlaze + AXI4-Lite (`0x44A00000`) | UART `9600` baud (`8-N-1`)

Dự án thiết kế lõi IP tùy chỉnh **`stepper_ip`** (`stepper_ip_v1_0`) chuẩn giao tiếp **AXI4-Lite Slave** bằng ngôn ngữ **VHDL**, tích hợp vào hệ thống vi xử lý mềm **MicroBlaze** trên kit **Digilent Arty A7-35T** (xung nhịp hệ thống **100 MHz**). Hệ thống điều khiển động cơ bước **28BYJ-48 12V DC** qua mạch đệm **ULN2003A** bằng 4 chân **Pmod JA** (`G13`, `B11`, `A11`, `D12` — chuẩn `LVCMOS33`), hỗ trợ cả 2 chế độ **Full-step** (`mode=0`) và **Half-step** (`mode=1`), đảo chiều, điều chỉnh tốc độ, chạy hữu hạn theo số bước hoặc chạy liên tục, đồng thời cung cấp menu kiểm thử **10 kịch bản (TC1–TC10)** qua **UART** trên Vitis.

---

## 1. Cấu trúc repository

```text
Dieu_khien_dong_co-buoc_fullhalf_step/
├── constraints/        # File ràng buộc chân .xdc (Pmod JA: G13, B11, A11, D12 - LVCMOS33)
├── docs/               # Báo cáo PDF và thư mục docs/images/ chứa ảnh minh họa README
├── ip_repo/            # Custom AXI4-Lite IP stepper_ip_v1_0 (VHDL, xgui, component.xml, driver Makefile đã vá)
├── prebuilt/           # Bản dựng sẵn: stepper_ip_design_wrapper.bit, .xsa và stepper_application.elf
├── scripts/            # Script Tcl xuất Block Design (stepper_ip_design.tcl)
├── sim/                # Testbench mô phỏng VHDL (Vivado XSim)
├── sw/                 # Mã nguồn phần mềm C trên Vitis (stepper_application/src/test_10TH_stepper.c, lscript.ld)
├── .gitignore          # Lọc file tạm/log sinh tự động của Vivado và Vitis
└── README.md           # Tài liệu giới thiệu, đấu nối và kết quả thực nghiệm
```

* Tài liệu báo cáo PDF được đặt trong thư mục `docs/`.
* Mã nguồn chính phía MicroBlaze là `sw/stepper_application/src/test_10TH_stepper.c` (đã loại bỏ file test phụ để tránh trùng hàm `main()`).

---

## 2. Kiến trúc hệ thống & Bản đồ thanh ghi AXI4-Lite

### Sơ đồ khối (`Block Design`)

Luồng điều khiển tổng thể: **PC (UART `9600` baud) ↔ AXI UART Lite ↔ MicroBlaze ↔ AXI Interconnect ↔ `stepper_ip_0` (`S00_AXI`) ↔ Pmod JA (`Pin 1–4`) ↔ ULN2003A ↔ 28BYJ-48**.

![Sơ đồ Block Design Vivado](docs/images/block_design.png)

### Bản đồ thanh ghi `stepper_ip` (`BASEADDR = 0x44A00000`)

| Offset | Tên thanh ghi | Quyền | Trường bit & chức năng |
| :--- | :--- | :--- | :--- |
| `0x00` | `REG_CTRL` | R/W | Điều khiển lõi: `en` (bit 0), `dir` (bit 1), `mode` (bit 2: `0` = Full-step, `1` = Half-step), `cont` (bit 3: chạy liên tục) |
| `0x04` | `REG_SPEED` | R/W | `speed_div` — bộ chia tần từ xung nhịp hệ thống `100 MHz` (`f_step = 100 MHz / speed_div`) |
| `0x08` | `REG_STEPS` | R/W | `target_steps` — số bước mục tiêu ở chế độ quay hữu hạn (`cont=0`) |
| `0x0C` | `REG_STATUS` | R | `busy`, `done` và bộ đếm bước hiện tại `step_cnt` (bit `31..16`) |

Bảng quy đổi tham khảo `speed_div` (clock `100 MHz`):

| Tần số bước | `5 Hz` (TC2) | `100 Hz` | `200 Hz` | `500 Hz` | `1000 Hz` |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `speed_div` | `20000000` | `1000000` | `500000` | `200000` | `100000` |

---

## 3. Đấu nối phần cứng & Lưu ý an toàn

Sử dụng **5 chân hàng trên của cổng Pmod JA** trên Arty A7-35T (nhìn thẳng vào đầu nối từ phía nút `PROG` sang chữ `JA`). Hàng dưới (`Pin 7–12`, sát mặt PCB) và `Pin 6` (`VCC 3.3V`) để trống hoàn toàn.

| Chân trên Arty A7-35T (Pmod JA) | Chân trên ULN2003A (`2PH124959A`) | Nguồn ngoài `12V DC` | Ghi chú |
| :--- | :--- | :--- | :--- |
| **Pin 1** (`G13`, hàng trên) | `IN1` | — | Tín hiệu pha 1 (`LVCMOS33`) |
| **Pin 2** (`B11`, hàng trên) | `IN2` | — | Tín hiệu pha 2 (`LVCMOS33`) |
| **Pin 3** (`A11`, hàng trên) | `IN3` | — | Tín hiệu pha 3 (`LVCMOS33`) |
| **Pin 4** (`D12`, hàng trên) | `IN4` | — | Tín hiệu pha 4 (`LVCMOS33`) |
| **Pin 5** (`GND`, hàng trên) | `GND` | Cực âm **`-` (`GND`)** | Nối chung mass toàn hệ thống |
| **Pin 6** (`VCC 3.3V`, hàng trên) | *Không nối* | *Không nối* | **Để trống hoàn toàn** |
| *Không nối* | `VCC` | Cực dương **`+12V`** | Đúng điện áp ghi trên tem động cơ |
| *Không nối* | Giắc trắng `P3` (5 chân) | — | Cắm giắc động cơ 28BYJ-48 |

**Lưu ý an toàn bắt buộc:**
* **Giữ nguyên chốt jumper `ON/OFF` (`<->`)** bên phải chân `VCC` trên board ULN2003A để cấp nguồn cho cuộn dây động cơ; chỉ tháo khi cần cách ly nguồn tải.
* **Không** cấp `5V` hoặc `12V` vào các chân logic `3.3V` của Pmod JA.
* Cấp nguồn cáp micro-USB (`J10`) nạp bitstream trước, sau đó mới bật nguồn ngoài `12V DC` và kiểm tra nhiệt độ IC `ULN2003A`.
* Kiểm tra đúng điện áp tem trên vỏ động cơ 28BYJ-48 (`12V DC` dùng nguồn `12V`, không cấp `12V` cho bản `5V`).

![Ảnh đấu nối phần cứng Arty A7-35T - ULN2003A - 28BYJ-48](docs/images/hardware_wiring.jpg)

---

## 4. Kết quả mô phỏng & Tài nguyên phần cứng

### Mô phỏng chức năng (`Vivado XSim`)

Kiểm chứng dạng sóng chuỗi xung 4 pha ở hai chế độ Full-step và Half-step, đảo chiều, tín hiệu `busy`/`done` và bộ đếm `step_cnt`.

![Dạng sóng mô phỏng Vivado XSim](docs/images/sim_waveform.png)

### Tài nguyên sử dụng & Định thời (`Implementation`)

Kết quả tổng hợp `Utilization` (LUT, FF, BRAM) và `Timing Summary` (WNS, WHS) sau bước Implementation trên `xc7a35ticsg324-1L`:

![Báo cáo Utilization và Timing Summary](docs/images/utilization_timing.png)

---

## 5. Kịch bản & Kết quả kiểm thử thực nghiệm (TC1–TC10)

Chương trình `test_10TH_stepper.c` giao tiếp qua **Vitis Serial Terminal** / **Tera Term** ở cổng `COM` tương ứng (trên máy phát triển: `COM12`), baud rate **`9600`**. Các phím lệnh hỗ trợ: `1`–`0` (chạy TC1–TC10), `s` (đọc thanh ghi `STATUS` hiện tại), `x` (dừng khẩn cấp `CTRL = 0`), `m` (hiện lại menu).

| Phím | Kịch bản | Mục tiêu & tham số chính | Tiêu chí kiểm tra | Kết quả thực tế |
| :---: | :--- | :--- | :--- | :--- |
| `1` | **TC1** | Đọc/ghi thanh ghi AXI4-Lite khi `en=0` (`0x0000000e`, `0x0001e240`, `0x00000400`) | Giá trị đọc lại khớp giá trị đã ghi | Đang cập nhật |
| `2` | **TC2** | Xuất chuỗi xung LED `5 Hz` (`mode=0` vs `mode=1`) | 4 LED `D1`–`D4` nháy đúng chuỗi Full-step / Half-step | Đang cập nhật |
| `3` | **TC3** | Kiểm tra góc quay `mode=0` (`512` / `1024` / `2048` bước) | Tương ứng `90°` / `180°` / `360°`, `done=1`, khớp `step_cnt` | Đang cập nhật |
| `4` | **TC4** | Kiểm tra góc quay `mode=1` (`1024` / `2048` / `4096` bước) | Tương ứng `90°` / `180°` / `360°`, `done=1`, khớp `step_cnt` | Đang cập nhật |
| `5` | **TC5** | Đảo chiều (`dir=0` rồi `dir=1`, `2048` bước) | Trục động cơ quay ngược lại và trở về vạch `0°` | Đang cập nhật |
| `6` | **TC6** | Quét tốc độ (`100` / `200` / `500` / `1000 Hz`) | So sánh thời gian quay và xác định ngưỡng mất bước | Đang cập nhật |
| `7` | **TC7** | Chạy liên tục (`cont=1`, đặt `target_steps=100`) | `step_cnt` vượt quá `100` bước cho tới khi nhấn phím dừng | Đang cập nhật |
| `8` | **TC8** | Dừng giữa chừng (abort khi đang chạy `4096` bước) | Ngắt `en=0` sau 2 giây, động cơ dừng ngay | Đang cập nhật |
| `9` | **TC9** | Trường hợp biên (`steps=0` khi `cont=0`, reset `done` giữa 2 lần chạy) | Xử lý an toàn biên `0`, xóa cờ `done`/`step_cnt` khi chạy mới | Đang cập nhật |
| `0` | **TC10** | Độ bền 5 chu kỳ thuận–ngược (`2048` bước, `~333 Hz`) | Hoàn thành ổn định, nhiệt độ motor và `ULN2003A` bình thường | Đang cập nhật |

![Log thực nghiệm trên Vitis Serial Terminal](docs/images/vitis_tc1_tc10_log.png)

---

## 6. Hướng dẫn nạp nhanh & Build lại từ mã nguồn

### Cách 1: Nạp nhanh từ bản dựng sẵn (`prebuilt/`)

1. Đấu nối phần cứng theo **Mục 3** (tạm tắt nguồn `12V DC`), cắm cáp micro-USB vào cổng **`J10`** trên Arty A7-35T.
2. Mở **Vitis 2022.2** → nạp `prebuilt/stepper_ip_design_wrapper.bit` (qua **Xilinx → Program Device**) và chạy `prebuilt/stepper_application.elf` trên `microblaze_0`.
3. Mở **Vitis Serial Terminal** hoặc **Tera Term** ở tốc độ **`9600` baud** (`8-N-1`), chọn phím `1` (`TC1`) trước rồi bật nguồn `12V DC` để chạy `TC2`–`TC10`.

### Cách 2: Dựng lại toàn bộ từ mã nguồn (Vivado & Vitis 2022.2)

1. Tạo project Vivado mới (chọn chip `xc7a35ticsg324-1L`, **không** đặt trong đường dẫn chứa tiếng Việt có dấu hoặc khoảng trắng).
2. Vào **Tools → Settings → IP → Repository** và trỏ tới thư mục `ip_repo/`.
3. Mở **Tcl Console** và chạy script dựng Block Design:
   ```tcl
   source "<duong_dan_toi_repo>/scripts/stepper_ip_design.tcl"
   ```
4. Thêm file ràng buộc trong `constraints/`, tạo HDL Wrapper, chạy **Generate Bitstream** và xuất **File → Export → Export Hardware...** (tích chọn **Include bitstream**) ra file `.xsa`.
5. Mở **Vitis 2022.2**, tạo platform `stepper_platform` từ file `.xsa` vừa xuất, tạo ứng dụng `stepper_application` (`Empty Application (C)`), import `sw/stepper_application/src/test_10TH_stepper.c` và `lscript.ld`, sau đó **Build Project** và **Run As → Launch Hardware**.

---

## 7. Xử lý lỗi kỹ thuật (Troubleshooting)

* **Lỗi build driver trên Vitis (`cc1.exe: fatal error: *.c: Invalid argument`):** Do file `Makefile` mặc định do Vivado sinh cho `stepper_ip_v1_0` sử dụng ký tự đại diện `*.h`, `*.c`, `*.o` trực tiếp. Cách khắc phục (đã áp dụng sẵn trong `ip_repo/`): sửa 3 dòng tương ứng trong `drivers/stepper_ip_v1_0/src/Makefile` (và bản sao trong BSP của Vitis nếu tái tạo platform từ `.xsa` cũ) sang hàm `wildcard` của GNU Make:
  ```makefile
  INCLUDEFILES=$(wildcard *.h)
  LIBSOURCES=$(wildcard *.c)
  OUTS = $(wildcard *.o)
  ```
* **Đèn `D1`–`D4` nháy bình thường nhưng động cơ đứng im hoặc chỉ rung:** Kiểm tra nguồn ngoài `12V DC` đã bật chưa, dây mass chung vào `Pmod JA Pin 5`, chốt jumper `ON/OFF` (`<->`) đã cắm khít chưa; nếu phần cứng ổn thì hạ tần số bước (tăng `speed_div`) hoặc kiểm tra thứ tự kích pha trong VHDL.
* **Không hiện menu trên Serial Terminal:** Đảm bảo chỉ mở một phần mềm terminal duy nhất cho cổng `COM`, đúng tốc độ `9600` baud; nếu dùng **Debug As** trên Vitis cần nhấn nút **Resume**.
* **Sai số góc nhỏ sau nhiều vòng quay:** Tỉ số truyền thực tế của hộp số động cơ bước 28BYJ-48 không tròn đúng `1:64`, nên khi quay liên tục nhiều vòng sẽ xuất hiện độ lệch góc nhỏ so với giá trị lý thuyết `2048`/`4096` bước.
