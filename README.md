# Vsgn.CAD

Bộ tool cho AutoCAD, viết bằng AutoLISP. Cài vào thư mục của user, không cần quyền admin.

## Cài đặt / cập nhật

1. Trên trang repo, bấm **Code > Download ZIP** rồi giải nén.
2. Copy thư mục `Vsgn.CAD.bundle` vào `%APPDATA%\Autodesk\ApplicationPlugins` (chưa có thì tạo mới, đã có bản cũ thì chép đè).
3. Nếu từng cài bản tên cũ, xóa thư mục `T2Tools.bundle` ở cùng chỗ đó.
4. Mở lại AutoCAD. Nếu được hỏi về bảo mật, chọn **Always Load**.

Command line hiện `Vsgn.CAD da load` là được.

## Lệnh

| Lệnh | Chức năng |
|---|---|
| `DONVI` | Đổi đơn vị file đang mở (mm, cm, m, inch, feet), tùy chọn scale toàn bộ Model theo đơn vị mới |
| `SC2P` | Chọn đối tượng, nhấp 2 điểm, nhập kích thước đúng để scale về kích thước đó |

Sau khi scale bằng `DONVI`, kiểm tra lại tỉ lệ viewport và cỡ chữ dim.
`SC2P` giữ nguyên vị trí điểm nhấp đầu tiên và bỏ qua đối tượng trên layer khóa.
