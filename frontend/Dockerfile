# Sử dụng Node.js bản 20
FROM node:20-alpine

# Thiết lập thư mục làm việc
WORKDIR /app

# Copy package.json để cài thư viện trước (tối ưu cache Docker)
COPY package*.json ./
RUN npm install

# Copy toàn bộ source code frontend vào (Docker sẽ tự động bỏ qua node_modules nhờ file .dockerignore)
COPY . .

# Build dự án Next.js
RUN npm run build

# Mở cổng 3000
EXPOSE 3000

# Khởi chạy server ở chế độ production
CMD ["npm", "start"]