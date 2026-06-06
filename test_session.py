#!/usr/bin/env python3
"""
Start the server first:
    zig build run

Then run the script:
    python3 test_session.py
"""

import socket
import sys

def send(sock: socket.socket, data: bytes) -> None:
    print(">>> Sending:")
    print(data.decode().rstrip())
    print()
    sock.sendall(data)

def recv(sock: socket.socket) -> bytes:
    sock.settimeout(0.01)
    data = b""
    while True:
        try:
            chunk = sock.recv(4096)
            if not chunk:
                break
            data += chunk
            # Heuristic: HTTP responses end with </soap:Envelope> or empty line
            if b"</soap:Envelope>" in data or (b"\r\n\r\n" in data and len(data) < 512):
                break
        except socket.timeout:
            break
    print(">>> Received:")
    print(data.decode().rstrip())
    print()
    return data

INFORM_XML = """<?xml version="1.0" encoding="UTF-8"?>
<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
  <soap:Header>
    <cwmp:ID soap:mustUnderstand="1">SESSION-123</cwmp:ID>
    <cwmp:SupportedCwmpVersions>1-0,1-1,1-2</cwmp:SupportedCwmpVersions>
  </soap:Header>
  <soap:Body>
    <cwmp:Inform>
      <DeviceId>
        <Manufacturer>ACME</Manufacturer>
        <OUI>001122</OUI>
        <ProductClass>Router</ProductClass>
        <SerialNumber>ABC123456</SerialNumber>
      </DeviceId>
      <Event soapenc:arrayType="cwmp:EventStruct[1]">
        <EventStruct>
          <EventCode>2 PERIODIC</EventCode>
          <CommandKey></CommandKey>
        </EventStruct>
      </Event>
      <MaxEnvelopes>1</MaxEnvelopes>
      <CurrentTime>2024-01-15T10:30:00</CurrentTime>
      <RetryCount>0</RetryCount>
      <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[0]">
      </ParameterList>
    </cwmp:Inform>
  </soap:Body>
</soap:Envelope>"""

GPV_RESPONSE_XML = """<?xml version="1.0" encoding="UTF-8"?>
<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
  <soap:Header/>
  <soap:Body>
    <cwmp:GetParameterValuesResponse>
      <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[2]">
        <ParameterValueStruct>
          <Name>Device.IP.Interface.1.Name</Name>
          <Value xsi:type="xsd:string">eth0</Value>
        </ParameterValueStruct>
        <ParameterValueStruct>
          <Name>Device.IP.Interface.1.Enable</Name>
          <Value xsi:type="xsd:boolean">true</Value>
        </ParameterValueStruct>
      </ParameterList>
    </cwmp:GetParameterValuesResponse>
  </soap:Body>
</soap:Envelope>"""

def make_request(body: str) -> bytes:
    return (
        f"POST / HTTP/1.1\r\n"
        f"Host: 127.0.0.1:8080\r\n"
        f"Content-Type: application/xml\r\n"
        f"Content-Length: {len(body.encode('utf-8'))}\r\n"
        f"\r\n"
        f"{body}"
    ).encode("utf-8")

def main():
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.connect(("127.0.0.1", 8080))

    # 1. CPE sends Inform
    send(sock, make_request(INFORM_XML))
    recv(sock)

    # 2. CPE sends empty POST to signal readiness
    send(sock, make_request(""))
    recv(sock)

    # 3. CPE sends GetParameterValuesResponse
    send(sock, make_request(GPV_RESPONSE_XML))
    recv(sock)

    # 4. CPE sends empty POST to signal readiness
    send(sock, make_request(""))
    recv(sock)

    # 5. CPE sends another GetParameterValuesResponse
    send(sock, make_request(GPV_RESPONSE_XML))
    recv(sock)

    print(">>> Closing connection.")
    sock.close()

if __name__ == "__main__":
    main()
