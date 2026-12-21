# Answers the health check's ping as DreamDaemon does, and anything else
# with the address the connection came from.
{
  pkgs,
  port,
}:
pkgs.writers.writePython3 "dreamdaemon" {} ''
  import socketserver
  import struct


  class Topic(socketserver.BaseRequestHandler):
      def handle(self):
          data = self.request.recv(4096)
          if data.startswith(b"\x00\x83"):
              reply = b"\x00\x83\x00\x05\x2a" + struct.pack("<f", 1)
          elif data:
              reply = self.client_address[0].encode() + b"\n"
          else:
              return
          self.request.sendall(reply)


  socketserver.ThreadingTCPServer.allow_reuse_address = True
  server = socketserver.ThreadingTCPServer(("0.0.0.0", ${toString port}), Topic)
  server.serve_forever()
''
