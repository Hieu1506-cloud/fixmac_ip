# Đề tài 7 – Bộ nhân cộng tích lũy FIXMAC Q16.16 có bão hòa

Báo cáo học phần **Thiết kế hệ thống nhúng**

- **Sinh viên:** Bùi Đức Hiếu
- **Mã sinh viên:** DT070117
- **Lớp:** L01
- **Giảng viên hướng dẫn:** ThS. Nguyễn Thanh Ngọc
- **Trường:** Học viện Kỹ thuật Mật mã

## 1. Giới thiệu

Đề tài thiết kế bộ nhân cộng tích lũy (Multiply–Accumulate, MAC) trên FPGA, sử dụng số dấu phẩy tĩnh có dấu Q16.16. Khối FIXMAC được đóng gói thành IP AXI4-Lite và tích hợp vào hệ thống MicroBlaze. Chương trình C trên Vitis điều khiển IP, kiểm tra kết quả và giao tiếp với máy tính qua UART.

Phép toán thực hiện:

`ACC = ACC + A × B`

Khi kết quả vượt miền biểu diễn Q16.16, IP giới hạn ACC tại giá trị biên phù hợp và bật cờ SAT, thay vì để kết quả tràn vòng.

## 2. Công cụ và phần cứng

- FPGA: Digilent Arty A7-35T.
- Vivado 2022.2 – thiết kế RTL, đóng gói IP, Block Design và mô phỏng.
- Vitis 2022.2 – lập trình MicroBlaze (standalone).
- VHDL và C.
- UART: 115200 baud, 8 bit dữ liệu, không parity, 1 stop bit (8N1).

## 3. Cấu trúc project

Các thành phần chính của bản mã nguồn gọn nhẹ:

| Thành phần | Nội dung |
| --- | --- |
| Project Vivado (`.xpr`, `.srcs`) | Block Design, HDL, constraints và testbench |
| `ip_repo/fixmac_ip_1_0/` | IP FIXMAC đã đóng gói, bao gồm `component.xml`, HDL và driver |
| `Vitis/design_1_wrapper.xsa` | Hardware specification để tạo Platform |
| `Vitis/fixmac/src/` | Chương trình C và linker script |
| Báo cáo PDF | Quy trình thiết kế, mô phỏng và kết quả thực nghiệm |

Các file HDL chính:

- `fixmac_core.vhd`: lõi nhân cộng tích lũy Q16.16.
- `fixmac_ip_v1_0_S_AXI.vhd`: giao tiếp AXI4-Lite, thanh ghi điều khiển và trạng thái.
- `fixmac_ip_v1_0.vhd`: module top của IP.
- `tb_fixmac_core.vhd`: testbench kiểm tra lõi FIXMAC.

Các thư mục cache, dữ liệu mô phỏng sinh tự động và workspace Vitis đầy đủ không cần thiết cho bản mã nguồn gọn nhẹ.

## 4. Nguyên lý hoạt động

Dữ liệu Q16.16 gồm 32 bit có dấu, với 16 bit phần lẻ. Giá trị thực bằng giá trị nguyên có dấu chia cho 65536. Miền biểu diễn:

- Nhỏ nhất: -32768 (`0x80000000`).
- Lớn nhất: 32767.9999847412109375 (`0x7FFFFFFF`).

MicroBlaze ghi hai toán hạng vào thanh ghi A, B và phát lệnh START. Lõi FIXMAC thực hiện phép toán, cập nhật ACC và thông báo hoàn thành. CPU đọc ACC và cờ trạng thái qua AXI4-Lite. Lệnh CLEAR đưa bộ tích lũy về 0.

### Bản đồ thanh ghi FIXMAC

Địa chỉ cơ sở: `0xC0000000`. Vùng địa chỉ được cấp phát: 64 KiB (`0xC0000000–0xC000FFFF`).

| Offset | Địa chỉ | Thanh ghi | Chức năng |
| --- | --- | --- | --- |
| 0x00 | 0xC0000000 | CTRL | Bit 0: START; bit 1: CLEAR |
| 0x04 | 0xC0000004 | A | Toán hạng A |
| 0x08 | 0xC0000008 | B | Toán hạng B |
| 0x0C | 0xC000000C | ACC | Kết quả tích lũy |
| 0x10 | 0xC0000010 | STATUS | Bit 0: BUSY; bit 1: DONE; bit 2: SAT |

## 5. Hướng dẫn mở và chạy project

### 5.1. Vivado

1. Tải repository về máy.
2. Mở file project `.xpr` bằng Vivado 2022.2.
3. Trong Settings → IP → Repository, cập nhật đường dẫn đến thư mục `ip_repo` nếu IP chưa được nhận diện.
4. Mở Block Design `design_1`, kiểm tra kết nối MicroBlaze, AXI Interconnect, AXI UART Lite và FIXMAC.
5. Kiểm tra địa chỉ FIXMAC là `0xC0000000` trong Address Editor.
6. Validate Design, sau đó chạy Generate Bitstream.
7. Khi cần cập nhật phần cứng, Export Hardware và chọn Include Bitstream để xuất XSA mới.

Để mô phỏng lõi, chọn `tb_fixmac_core` làm Simulation Top và chạy Behavioral Simulation. Quan sát `a_in`, `b_in`, `acc_out`, `busy`, `done`, `sat` và `test_pass`. Với các bus Q16.16, chọn hiển thị số dấu phẩy tĩnh có dấu, 16 bit phần lẻ.

### 5.2. Vitis

1. Mở Vitis 2022.2 và tạo một workspace mới.
2. Tạo Platform Project từ `Vitis/design_1_wrapper.xsa`, chọn processor `microblaze_0` và domain standalone.
3. Build Platform để tạo BSP. Đảm bảo BSP có driver của FIXMAC và UART được khai báo đúng.
4. Tạo Application Project tên `fixmac`, sử dụng Platform vừa tạo và mẫu Hello World.
5. Chép các file trong `Vitis/fixmac/src/` vào thư mục src của Application.
6. Build Application, kết nối Arty A7 và chạy trên hardware.
7. Mở Vitis Serial Terminal, chọn cổng COM thực tế của board, cấu hình 115200 baud, 8N1.

**Lưu ý:** Nếu XSA không chứa bitstream, vẫn có thể dùng nó để tạo Platform và build phần mềm. Để chạy trên FPGA, cần bitstream tương ứng; có thể tạo lại từ project Vivado và export XSA kèm bitstream. Không sử dụng bitstream thuộc thiết kế khác.

## 6. Kiểm thử trên UART

Chương trình tự động chạy chín ca kiểm thử và hỗ trợ nhập lệnh từ bàn phím.

| Lệnh | Chức năng |
| --- | --- |
| `mac A B` | Thực hiện ACC = ACC + A × B |
| `clear` | Xóa bộ tích lũy |
| `acc` | Đọc giá trị ACC |
| `status` | Đọc thanh ghi trạng thái |
| `test` | Chạy lại bộ kiểm thử tự động |
| `help` | Hiển thị danh sách lệnh |

Ví dụ kiểm thử tích lũy:

```text
clear
mac 3.5 4
mac 2 3
acc
```

Kết quả ACC lần lượt dự kiến là 14 và 20.

Ví dụ kiểm thử bão hòa:

```text
clear
mac 30000 2
clear
mac -30000 2
```

Kết quả dự kiến: bão hòa dương `0x7FFFFFFF` và bão hòa âm `0x80000000`, với SAT = 1.

## 7. Kết quả thực nghiệm

Kết quả ghi nhận trên Vitis Serial Terminal: **RESULT 9/9**.

| Test | Chế độ | A | B | ACC | SAT |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | CLEAR | 2.5 | 3 | 7.5 | 0 |
| 2 | KEEP | 1.5 | 2 | 10.5 | 0 |
| 3 | KEEP | -4 | 3 | -1.5 | 0 |
| 4 | KEEP | -2 | -2 | 2.5 | 0 |
| 5 | KEEP | 0 | 12 | 2.5 | 0 |
| 6 | CLEAR | 0.5 | 0.25 | 0.125 | 0 |
| 7 | CLEAR | 30000 | 2 | 32767.99998474… | 1 |
| 8 | CLEAR | -30000 | 2 | -32768 | 1 |
| 9 | CLEAR | 1 | 1 | 1 | 0 |

CLEAR nghĩa là xóa ACC trước phép tính; KEEP nghĩa là giữ kết quả tích lũy trước đó. Giá trị bão hòa dương được hiển thị là 32767.9999 trên UART do chương trình in bốn chữ số thập phân.

Kết quả mô phỏng và kiểm thử trên kit xác nhận các chức năng nhân cộng tích lũy, phép toán có dấu, phần lẻ, xóa ACC và bão hòa hai chiều trong các ca kiểm thử đã thực hiện.
