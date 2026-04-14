# Hướng dẫn chi tiết hệ thống AI Agent (Nlap-NFI)

Tài liệu này cung cấp một cái nhìn chuyên sâu và toàn diện nhất về toàn bộ dự án Nlap-NFI Agent. Bao gồm cơ sở lý thuyết kiến trúc, phân tích mã nguồn chi tiết, luồng dữ liệu (Data Flow) hệ thống, cách thức giao tiếp sâu của ứng dụng và hướng dẫn triển khai thực tế bằng hệ sinh thái Docker.

---

## 1. Cơ sở lý thuyết và Kiến trúc Công nghệ

Dự án phát triển sử dụng **Kiến trúc Tách rời (Decoupled Architecture)** - giao diện người dùng và máy chủ logic AI nằm ở 2 thực thể hoàn toàn độc lập. Chúng trò chuyện với nhau qua HTTP API và HTTP Streaming (nhận dữ liệu trực tiếp khi văn bản máy đọc chưa tạo xong).

### 1.1 Khung tương tác Giao diện: CopilotKit (Next.js)
**CopilotKit** không chỉ đơn thuần là một thư viện UI mà là một bộ engine nguyên sơ để xây dựng các AI Copilot tương tác sâu vào sản phẩm.
- **Frontend Components**: Trong dự án, ta nhúng `<CopilotSidebar />` vào file page `frontend/app/page.tsx`. Component này xử lý:
  - Vẽ ra được toàn bộ khung Giao diện (Input bar, Box list, Typing indicators, Animations...).
  - Quản lý trạng thái và bộ đệm lịch sử chat ở phạm vi client theo chuẩn mảng object: `[{ role: "user", content: "..." }, { role: "assistant", ... }]`.
  - Kết nối liên tục với lớp cầu nối Middleware nội khối (bên trong Next.js server).
- **CopilotRuntime (Middleware Bridge)**: File cầu nối tồn tại trong route `frontend/app/api/copilotkit/route.ts`.
  - Thay vì để Client Web gửi thông tin đi lung tung, CopilotKit bắt Next.js dựng sẵn một Serverless function làm điểm đón request.
  - Từ Middleware này, thuộc tính `LangGraphHttpAgent` xác định cấu hình "Máy chủ AI đầu cuối" bằng thông tin của `process.env.LANGGRAPH_DEPLOYMENT_URL`. Yêu cầu khi đi tới đây sẽ bị Route bắt lại và tống bay qua Backend xử lý.

### 1.2 Trí tuệ cốt lõi: LangChain & LangGraph (Python)
LangGraph là phần lõi tư duy được sử dụng cho engine AI, đảm bảo cho các tác vụ suy luận của AI chạy mạnh mẽ nhưng nằm trong sự kiểm soát cấu trúc và có khả năng tích hợp công cụ (Tools/Functions).
- **Mô hình State Machine (`MessagesState`)**: Lập trình viên không ép AI giải quyết cả cục lớn bằng 1 đoạn code. Mã khối LangGraph khởi tạo `graph = StateGraph(MessagesState)` trong `main.py`. Nó coi luồng dữ liệu xuyên suốt trò chuyện là một "Mạch trạng thái chung", các cục tin nhắn (HumanMessage, AIMessage) sẽ được liên tục nối (append) vào "Mạch" này sau mỗi bước di chuyển đi qua các quy trình Node.
- **Node và Edges (Nút và Cạnh định tuyến)**:
  - Bản thân một hàm python `mock_llm` là một **Node** có quyền nhúng tay sửa đổi Mạch trạng thái.
  - Dòng lệnh `graph.add_edge(START, "mock_llm")` chỉ đạo luồng dữ liệu khi vừa bắt đầu phải bay trực tiếp tới Node này. Xử xong thì bay tới cổng `END` để dừng hoàn thành chu trình. Cấu trúc logic Graph này đặc biệt giá trị dùng để tạo ra các Workflow chạy đi chạy lại (vòng lặp AI - Agentic Loop) dễ dàng khi thêm công cụ (vd Web Search tool).
- **Memory (`MemorySaver`)**: Cố hữu của LLM là thiết kế dạng Stateless (hỏi xong sẽ quên). Thuộc tính `checkpointer=MemorySaver()` cấp cho Graph năng lực lưu Thread Context ở hệ thống (RAM hoặc Database). Nhờ đó, máy chủ nhớ được câu thoại thứ 1, 2, 3 của người dùng trước khi phản hồi các câu tiếp theo.
- **Model Engine**: Object `ChatGoogleGenerativeAI(model="gemini-2.5-flash")` được nối vào graph. Chữ "flash" ám chỉ loại Model thế hệ mới có tốc độ nhả chữ (Token-per-second - TPS) rất khủng khiếp của hệ thống máy chủ Google, tiết giảm chi phí nhưng độ thông minh vẫn cực kì nhạy bén bén.

### 1.4 Lớp bọc mạng: FastAPI & AG UI Wrapper
- **FastAPI**: Backend framework của Python nổi bật với phương pháp ASGI (Asynchronous Server Gateway Interface/Cổng xử lý bất đồng bộ). Nó chuyên trị các dự án dồn dập nhiều Event-driven và Streaming mà tốc độ đôi khi ngang ngửa NodeJS hoặc Go.
- **ag_ui_langgraph (`add_langgraph_fastapi_endpoint`)**: Lớp Adapter thần thánh do dự án mang lại. Thông thường, LangChain/LangGraph trả ra một luồng dữ liệu (Stream) dạng riêng, CopilotKit ở giao diện lại đòi định dạng riêng. Không có API này, bạn phải viết hàng đống lệnh Websockets hoặc SSE để tự xả từng dòng log cho tương thích. Hàm `add_langgraph_fastapi_endpoint` đã bọc trọn gói Graph của bạn thành 1 API `/` giao tiếp hoàn hảo giữa tiêu chuẩn Payload của Front và Back.

---

## 2. Giải phẫu mã nguồn & Luồng đi tin nhắn (Message Control Flow)

Dưới đây là một hành trình "Bằng cách nào một con AI ở xa biết bạn viết gì và cách nó trả tin nhắn về?" khi bạn gửi từ **"Hello"**.

### Bước 1: Tiếp nhận Tín hiệu Client (Frontend UI)
- Bạn gõ "Hello" -> Chọn ấn Send trên thanh `<CopilotSidebar />`.
- Component tự động gói chữ "Hello" vào file JSON payload. Bắn một HTTP POST nội mạng ảo gọi `POST /api/copilotkit` mang theo lịch sử toàn bộ file text ở khung hiển thị lên đường.

### Bước 2: Middleware Next.js Định hướng (API Route)
- Server Next.js (`route.ts`) nhận thấy có người gõ cửa phòng `/api/copilotkit`.
- Hàm `POST` được kích hoạt theo các đoạn chỉ định của `CopilotRuntime()`. 
```typescript
const runtime = new CopilotRuntime({
  agents: {
    // Nó đọc thấy khai báo này và nhận ra Agent là đồ ngoài luồng (HTTP)
    sample_agent: new LangGraphHttpAgent({ url: process.env.LANGGRAPH_DEPLOYMENT_URL })
  }
});
```
- Middlewares này đóng vai rơ-le điện, nó Forward tiếp cái thư từ UI qua địa chỉ `http://localhost:8123/` (Backend Python Server đang chực sẵn).

### Bước 3: Backend FastAPI Vận Tải Lên Não
- Data xuyên xuống Port 8123 của Server Python. Vào chính diện hàm `add_langgraph_fastapi_endpoint(..., path="/")` trong `main.py`.
- Tín hiệu trích xuất chữ "Hello" đưa vào cấu trúc `[HumanMessage(content="Hello")]` và khởi chạy vòng tuần hoàn `graph.invoke`.

### Bước 4: Chạy Đồ thị LangGraph (Trí Tuệ Nhân Tạo thực thi)
- Bắt đầu ở cửa `START` rồi trượt lên node định tuyến `mock_llm(state: MessagesState)`.
- Bên trong Code `mock_llm`:
  ```python
  # 1. Trích xuất lõi model
  model = ChatGoogleGenerativeAI(model="gemini-2.5-flash")
  
  # 2. Khởi tạo một thông báo cấu hình nhân cách ảo 
  system_message = SystemMessage(content="Bạn là trợ lý ảo nhiệt tình của team nlap-nfi-agent...")
  
  # 3. Trộn file cấu hình và toàn bộ tin nhắn ("Hello") 
  # Hàm ainvoke gọi lên Server Máy chủ Google Gemini chờ câu trả lời API.
  response = await model.ainvoke([system_message, *state["messages"]])
  
  # 4. Khi Google trả lời object response, găm nó ngược vào bộ trạng thái (state)
  return {"messages": response}
  ```
- Gemini trả lời. Biểu đồ Graph hoàn chỉnh tới `END`.

### Bước 5: Phản Chuyển Dữ Liệu Ngược Giao Diện (Streaming Magic)
- Ở quá trình số `3` bên trên (`ainvoke`), điều tuyệt vời của Streaming là AI không giữ kín câu chữ cho đến khi nói xong chữ cuối cùng. Model Gemini sẽ xả từ nhỏ "Hi", " " , "t", "r" , "ợ" ra các hạt `chunk` token.
- Object `ag_ui_langgraph` dùng sự thần kỳ của FastAPI hốt toàn bộ từng chuỗi ký tự này bắn súng máy dồn ngược qua kết nối HTTP hở mạch về Server NextJS (ở cổng 3000).
- Hệ máy Web NextJS (ở cổng 3000) hất nó xuống thẳng màn hình `<CopilotSidebar />` (Cổng 80) xuất hiện dòng hiển thị cực mượt như bot đang mổ cò bàn phím theo tốc độ milliseconds ngoài đời thực.

---

## 3. Triển khai chuẩn Thực Tế (Production Containerization)

Để ứng dụng siêu cấp của bạn chạy trên Server không bị lỗi máy móc "trên Win thì lỗi, lên MAC thì xung đột bản quyền phần mềm", Hệ thống dự án dùng Docker cô lập vòng kín từng dự án.

### 3.1. Phân tích lõi Python Server (`backend.Dockerfile`)
Bức tranh tối ưu kinh ngạc của nhánh ảo này:
```dockerfile
# (1) Image "slim": Đem Python 3.12 sạch rác tới, tiết kiệm cực nhiều RAM nếu chạy VPS 1GB.
FROM python:3.12-slim
WORKDIR /app

# (2) Hệ quản lý Tối tân "UV":
# Thay vì dùng trình PIP ì ạch từ thời trung cổ của Python. Ở đây sử dụng "uv". "uv" là tool sinh ra bởi lập trình viên Rust, có khả năng cài cắm framework ML hàng Gigabytes trong vài chục giây so với chục phút trước đó.
RUN pip install uv
COPY . /app/
# Cài siêu tốc tất cả bằng UV.
RUN uv pip install --system fastapi uvicorn copilotkit ag_ui_langgraph langchain-google-genai langgraph python-dotenv pydantic

EXPOSE 8123
# (3) Host 0.0.0.0: Cho phép docker bắt nối mạng bên trong thùng chui ra vùng bên ngoài.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8123"]
```

### 3.2. Phân tích lõi Next.js Frontend (`frontend/Dockerfile`)
Frontend NextJS khá kén môi trường nên ta có thiết kế Docker Build Cache phân tầng:
```dockerfile
FROM node:20-alpine
WORKDIR /app

# CHÚ Ý: Điểm nhấn trí tuệ thiết kế
# Tại sao chỉ copy file json vào trong khi bên Python lại COPY . (toàn bộ code)?
# Docker chạy theo các Tầng, nếu bạn sửa mảng chữ trên màn hình Web. Tầng COPY package.json vẫn giữ cũ (vì package ko đổi) nên lệnh RUN npm install sẽ lấy từ Cache Đã Cài sẵn. Phép thuật này giảm thời gian Build/Deploy lại container Next từ 4 phút rưỡi xuống còn vọn vẹn 10 giây.
COPY package*.json ./
RUN npm install

# Giờ mới đưa thân code vào
COPY . .

# Xây dựng tĩnh Web App thành các tệp tin minified siêu nhẹ trước khi chạy.
RUN npm run build
EXPOSE 3000
CMD ["npm", "start"]
```

### 3.3. Bộ não liên hiệp Mạng Lưới qua (`docker-compose.yaml`)
2 Cái hộp nằm riêng trên Server, sao máy này gọi được máy kia? Chân mệnh được định lý bằng "Docker Virtual Networks".

```yaml
services: # Khởi xướng 2 dịch vụ độc lập
  backend:
    build: 
      context: .
      dockerfile: backend.Dockerfile
    ports:
      - "8123:8123" 
    env_file:
      - .env # Chìa khoá GOOGLE_API_KEY không bị hớ hênh trên internet mang trực tiếp vào ram Box này.
    networks:
      - agent_network # Quăng vào chung 1 lưới

  frontend:
    build:
      context: ./frontend
    ports:
      - "3000:3000"
    environment:
      # KHÁI NIỆM MẠNG DNS: Route từ NextJS không sử dụng "localhost". Trong Docker Frontend, Localhost là vùng bụng của nó. Để gõ cửa cái box Python, docker-compose tự có Máy chủ DNS định tuyến chữ "backend" thành địa chỉ nhà IP thực của Box nằm sát mình trong vùng Vlan agent_network.
      - LANGGRAPH_DEPLOYMENT_URL=http://backend:8123
    depends_on:
      - backend # Cấu trúc quy trình rào chắn: Tao phải đợi thằng Backend khởi động và mở cổng TCP xong xuôi Tao mới vào việc. Tránh sự cố Crash vì backend sập lúc khởi đầu.
    networks:
      - agent_network # Quăng chung với hộp Backend

networks:
  agent_network:
    driver: bridge # Đường ống nối liền mạch bằng chuẩn driver Bridge của Docker cực tốc độ.
```

### 3.4. Quá trình Thực chiến (Sử dụng lệnh thế nào khi mang lên VPS Server của bạn)
Hành trình deploy ra môi trường thực tiễn chỉ đơn giản bằng 4 bước thần sầu:

*   **Bước 1: Nạp Key AI**:
    Khi kéo code vào thư mục VPS CentOS/Ubuntu. Trong thư mục gốc (Nơi chứa file compose), mở command shell: 
    ```bash
    echo "GOOGLE_API_KEY=AIzaSyA_mã_của_bạn_nằm_ở_đây" > .env
    ```
*   **Bước 2: Gõ chuỗi ấn chú Deploy tự động liên lục địa hoàn hảo**:
    ```bash
    docker-compose up -d --build
    ```
    *Lệnh `-d` nghĩa là "Detached". System sẽ âm thầm chạy chìm xuống đáy hệ điều hành Linux. Dù bạn tắt Terminal, tắt máy tính thì server web NextJS và bot logic vẫn sống mãi và tự chạy lại kể cả khi server VPS Vultr bị khởi động lại.*
*   **Bước 3: Tận hưởng siêu phẩm**:
    Tìm địa chỉ IP public của VPS. Bật điện thoại hoặc máy Mac ở công ty truy cập vào Web browser: `http://<IP-Public>:3000`. Cửa sổ `<CopilotSidebar />` sẽ hiện ra để bạn test luồng giao tiếp chóp đỉnh mà chúng ta vừa giải tầng lớp code phía trên. Tốc độ sẽ vô cùng vi diệu.
