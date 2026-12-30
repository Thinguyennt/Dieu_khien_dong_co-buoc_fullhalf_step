# Điều khiển động cơ bước 28BYJ-48 bằng Custom AXI4-Lite IP trên FPGA (MicroBlaze)

> **Học phần:** Thiết kế hệ thống nhúng — Bộ môn Điện tử máy tính, Học viện Kỹ thuật Mật mã  
> **Sinh viên thực hiện:** Nguyễn Trọng Thi — Mã SV: `DT070244`  
> **Phần cứng & Phần mềm:** Digilent Arty A7-35T (`xc7a35ticsg324-1L`) | Vivado & Vitis 2022.2 | Module ULN2003A (`2PH124959A`) | Động cơ bước 28BYJ-48 12V DC  
> **Giao tiếp & Địa chỉ nền:** MicroBlaze + AXI4-Lite (`0x44A00000`) | UART `9600` baud (`8-N-1`)

Dự án thiết kế lõi IP tùy chỉnh **`stepper_ip`** (`stepper_ip_v1_0`) chuẩn giao tiếp **AXI4-Lite Slave** bằng ngôn ngữ **VHDL**, tích hợp vào hệ thống vi xử lý mềm **MicroBlaze** trên kit **Digilent Arty A7-35T** (xung nhịp hệ thống **100 MHz**). Hệ thống điều khiển động cơ bước **28BYJ-48 12V DC** qua mạch đệm **ULN2003A** bằng 4 chân **Pmod JA** (`G13`, `B11`, `A11`, `D12` — chuẩn `LVCMOS33`), hỗ trợ cả 2 chế độ **Full-step** (`mode=0`) và **Half-step** (`mode=1`), đảo chiều, điều chỉnh tốc độ (có ngưỡng bảo vệ `safe_div >= 50000`), chạy hữu hạn theo số bước hoặc chạy liên tục, đồng thời cung cấp menu kiểm thử **10 kịch bản (TC1–TC10)** qua **UART** trên Vitis.

---

## 1. Cấu trúc repository

```text
Dieu_khien_dong_co-buoc_fullhalf_step/
├── constraints/        # File ràng buộc chân .xdc (Pmod JA: G13, B11, A11, D12 - LVCMOS33)
├── docs/               # Thư mục docs/images/ chứa ảnh minh họa README (báo cáo PDF sẽ cập nhật sau)
├── ip_repo/            # Custom AXI4-Lite IP stepper_ip_v1_0 (VHDL, xgui, component.xml, driver Makefile đã vá)
├── prebuilt/           # Bản dựng sẵn: stepper_ip_design_wrapper.bit, .xsa và stepper_application.elf
├── scripts/            # Script Tcl xuất Block Design (stepper_ip_design.tcl)
├── sim/                # Testbench mô phỏng VHDL (tb_stepper_ip.vhd — Vivado XSim)
├── sw/                 # Mã nguồn phần mềm C trên Vitis (stepper_application/src/test_10TH_stepper.c, lscript.ld)
├── .gitignore          # Lọc file tạm/log sinh tự động của Vivado và Vitis
└── README.md           # Tài liệu giới thiệu, đấu nối và kết quả thực nghiệm
```

* Báo cáo PDF chi tiết sẽ được bổ sung vào thư mục `docs/` sau.
* Mã nguồn chính phía MicroBlaze là `sw/stepper_application/src/test_10TH_stepper.c` (đã loại bỏ file test phụ để tránh trùng hàm `main()`).

---

## 2. Kiến trúc hệ thống & Bản đồ thanh ghi AXI4-Lite

### Sơ đồ khối (`Block Design`)

Luồng điều khiển tổng thể: **PC (UART `9600` baud) ↔ AXI UART Lite ↔ MicroBlaze ↔ AXI Interconnect ↔ `stepper_ip_0` (`S00_AXI`) ↔ Pmod JA (`Pin 1–4`) ↔ ULN2003A ↔ 28BYJ-48**.

![Sơ đồ Block Design Vivado](docs/images/block_design.jpg)

### Bản đồ địa chỉ (`Address Editor`)

![Bản đồ địa chỉ AXI4-Lite trên Vivado](docs/images/address_editor.jpg)

### Bản đồ thanh ghi `stepper_ip` (`BASEADDR = 0x44A00000`)

| Offset | Tên thanh ghi | Quyền | Trường bit & chức năng |
| :--- | :--- | :--- | :--- |
| `0x00` | `REG_CTRL` | R/W | Điều khiển lõi: `en` (bit 0), `dir` (bit 1), `mode` (bit 2: `0` = Full-step, `1` = Half-step), `cont` (bit 3: chạy liên tục) |
| `0x04` | `REG_SPEED` | R/W | `speed_div` — bộ chia tần từ xung nhịp hệ thống `100 MHz` (`f_step = 100 MHz / safe_div`, lõi tự kẹp tối thiểu `safe_div = 50000`) |
| `0x08` | `REG_STEPS` | R/W | `target_steps` — số bước mục tiêu ở chế độ quay hữu hạn (`cont=0`) |
| `0x0C` | `REG_STATUS` | R | `busy`, `done` và bộ đếm bước hiện tại `step_cnt` (bit `31..16`) |

Bảng quy đổi tham khảo `speed_div` (clock `100 MHz`):

| Tần số bước | `5 Hz` (TC2) | `100 Hz` | `200 Hz` | `500 Hz` | `1000 Hz` | `2000 Hz` (trần an toàn) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `speed_div` | `20000000` | `1000000` | `500000` | `200000` | `100000` | `50000` |

> **Ghi chú:** Trong `stepper_core.vhd`, mọi giá trị `speed_div < 50000` đều bị tự động ép lên `safe_div = 50000` (`500 µs/bước`, tối đa `2000 Hz`) để tránh phát xung quá nhanh gây trượt bước. Khi `en = 0`, `resetn = 0` hoặc hoàn thành đủ `target_steps` (`cont = 0`), `step_out[3:0]` tự động ngắt về `0000` để chống nóng cuộn dây động cơ.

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

![Ảnh đấu nối phần cứng Arty A7-35T - ULN2003A - 28BYJ-48](docs/images/hardware_setup.jpg)

---

## 4. Kết quả mô phỏng & Tài nguyên phần cứng

### Mô phỏng chức năng (`Vivado XSim`)

Testbench `sim/tb_stepper_ip.vhd` kiểm chứng trực tiếp lõi `stepper_ip_v1_0` qua giao tiếp AXI4-Lite với 6 nhóm kịch bản (đọc/ghi thanh ghi, Full-step CW + `safe_div`, Half-step CCW, chạy liên tục `cont=1`, dừng giữa chừng `Abort`, biên `target_steps=0`). Toàn cảnh mô phỏng kéo dài **`10.85 ms`**:

![Toàn cảnh dạng sóng mô phỏng Vivado XSim](docs/images/sim_waveform.jpg)

* **Chi tiết Full-step thuận (`test_case = 2`, vùng `0 → 2000 µs`):** Chuỗi pha đúng thứ tự `0011 → 0110 → 1100 → 1001`. Dù ghi `cmd_speed_div = 10`, mỗi bước vẫn giữ đúng `500 µs`, xác nhận bộ chặn dưới `safe_div = 50000` hoạt động chính xác:

![Chi tiết 4 pha Full-step và kiểm chứng safe_div](docs/images/sim_fullstep_zoom.jpg)

* **Chi tiết Half-step đảo chiều (`test_case = 3`, vùng `2000 → 6000 µs`):** Phát đủ 8 trạng thái `0011 → 0001 → 1001 → 1000 → 1100 → 0100 → 0110 → 0010` (`cmd_dir = 1`, `cmd_mode = 1`, `cmd_speed_div = 50000`):

![Chi tiết 8 pha Half-step đảo chiều](docs/images/sim_halfstep_zoom.jpg)

### Tài nguyên sử dụng & Định thời (`Implementation`)

Kết quả sau bước Implementation trên `xc7a35ticsg324-1L`:

![Báo cáo tài nguyên sử dụng (Utilization)](docs/images/utilization.jpg)

Kết quả **Timing Summary** đạt toàn bộ ràng buộc thời gian ở xung nhịp `100 MHz` (`WNS = 0.885 ns`, `TNS = 0.000 ns`, `WHS = 0.028 ns`, `THS = 0.000 ns`, `WPWS = 3.000 ns`, `0` endpoint lỗi):

![Báo cáo Timing Summary sau Implementation](docs/images/timing_summary.jpg)

---

## 5. Kịch bản & Kết quả kiểm thử thực nghiệm (TC1–TC10)

Chương trình `test_10TH_stepper.c` giao tiếp qua **Vitis Serial Terminal** / **Tera Term** ở cổng `COM` tương ứng (trên máy phát triển: `COM12`), baud rate **`9600`**. Các phím lệnh hỗ trợ: `1`–`0` (chạy TC1–TC10), `s` (đọc thanh ghi `STATUS` hiện tại), `x` (dừng khẩn cấp `CTRL = 0`), `m` (hiện lại menu).

### Video minh chứng thực nghiệm (TC1–TC10)

* **TC1 — Đọc/ghi thanh ghi AXI4-Lite:** Kiểm tra đọc/ghi các thanh ghi cấu hình khi `en = 0`.



https://github.com/user-attachments/assets/659b96ae-05ab-4b3b-a3d2-6871c3021e76



* **TC2 — Chuỗi xung LED 5 Hz (`mode=0` vs `mode=1`):** Quan sát thứ tự nháy 4 LED trên module ULN2003A ở chế độ Full-step và Half-step.



https://github.com/user-attachments/assets/3896331b-42da-4800-b764-025dfc7faaa8



* **TC3 — Góc quay `mode=0` (`512` / `1024` / `2048` bước):** Kiểm chứng góc quay Full-step, `done = 1` và `step_cnt` khớp số bước mục tiêu.



https://github.com/user-attachments/assets/46a9068a-25e8-4354-8983-bb3b02037984



* **TC4 — Góc quay `mode=1` (`1024` / `2048` / `4096` bước):** Kiểm chứng góc quay Half-step tương ứng `90°` / `180°` / `360°`.



https://github.com/user-attachments/assets/1ee7eabb-9917-4b7c-a610-1daf1f3ac8eb



* **TC5 — Đảo chiều & quay về vạch 0:** Quay thuận rồi đảo chiều ngược lại trở về vị trí ban đầu.



https://github.com/user-attachments/assets/2c8812b7-5d49-41dc-8fe2-57c627fc0609



* **TC6 — Quét tốc độ (`100` / `200` / `500` / `1000 Hz`):** So sánh tốc độ quay theo `speed_div` và khả năng bám bước.



https://github.com/user-attachments/assets/95745736-7716-400c-821c-1940cdaf06af



* **TC7 — Chạy liên tục (`cont=1`):** Động cơ quay vượt mốc `target_steps` cho tới khi người dùng ra lệnh dừng.



https://github.com/user-attachments/assets/067d4f93-491d-4f60-9578-9cc481f01741



* **TC8 — Dừng giữa chừng (`abort`):** Ngắt `en = 0` khi động cơ đang chạy, kiểm chứng động cơ dừng và ngắt cuộn dây tức thời.



https://github.com/user-attachments/assets/f04352e5-5b5b-43d4-bdac-6f3a2c451d60



* **TC9 — Trường hợp biên (`steps=0`, reset `done`):** Kiểm tra xử lý biên `target_steps = 0` và xóa cờ giữa hai lần chạy.



https://github.com/user-attachments/assets/fc6c48a7-ac08-4ccf-9dbc-db4c7e31d510



* **TC10 — Độ bền 5 chu kỳ thuận–ngược:** Kiểm tra hoạt động ổn định liên tiếp qua 5 chu kỳ đảo chiều.






https://github.com/user-attachments/assets/7a770462-f3d8-4065-ab76-760b8091d9db





![Log thực nghiệm trên Vitis Serial Terminal](docs/images/uart_terminal_tc.jpg)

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
