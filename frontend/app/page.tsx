import { CopilotSidebar } from "@copilotkit/react-core/v2"; 

export default function Page() {
  return (
    <main className="flex min-h-screen flex-col items-center justify-center p-24">
      <h1 className="text-4xl font-bold">Hệ thống AI Agent nlap-nfi</h1>
      <p className="mt-4">Thử nhấn vào nút chat ở góc phải bên dưới nhé!</p>
      
      {/* Khung chat */}
      <CopilotSidebar />
    
    </main>
  );
}