# Sử dụng Python 3.12 bản siêu nhẹ
FROM python:3.12-slim

# Thiết lập thư mục làm việc trong container
WORKDIR /app

# Cài đặt uv (package manager bạn đang dùng)
RUN pip install uv

# Copy file requirements hoặc lock (Nếu bạn có pyproject.toml hoặc uv.lock thì copy vào trước để tối ưu cache)
# Ở đây ta copy toàn bộ code vào
COPY . /app/

# Cài đặt các thư viện cần thiết thông qua uv
RUN uv pip install --system fastapi uvicorn copilotkit ag_ui_langgraph langchain-google-genai langgraph python-dotenv pydantic

# Mở cổng 8123 ra bên ngoài
EXPOSE 8123

# Lệnh khởi chạy server
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8123"]