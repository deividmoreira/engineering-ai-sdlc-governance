import { EventEmitter } from "node:events";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { createServer, type Server } from "node:http";
import https from "node:https";
import type { AddressInfo } from "node:net";
import os from "node:os";
import path from "node:path";
import { PassThrough } from "node:stream";
import tls from "node:tls";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  FISERV_CORPORATE_ROOT_CAS,
  buildCorporateTrustStore,
  createCorporateTransport,
  getTransportErrorCode,
  isTlsTrustError
} from "../src/utils/corporateTlsTransport";

describe("buildCorporateTrustStore", () => {
  it("combines public roots with the embedded corporate CA", () => {
    const cas = buildCorporateTrustStore({}, () => "", undefined);

    expect(cas).toEqual([...tls.rootCertificates, ...FISERV_CORPORATE_ROOT_CAS]);
    expect(FISERV_CORPORATE_ROOT_CAS[0]).toContain("BEGIN CERTIFICATE");
  });

  it("re-includes NODE_EXTRA_CA_CERTS because an explicit ca replaces Node's default store", () => {
    const readCaFile = vi.fn().mockReturnValue("EXTRA-PEM");
    const cas = buildCorporateTrustStore({ NODE_EXTRA_CA_CERTS: " /certs/zscaler.crt " }, readCaFile, undefined);

    expect(readCaFile).toHaveBeenCalledWith("/certs/zscaler.crt");
    expect(cas.at(-1)).toBe("EXTRA-PEM");
  });

  it("ignores an unreadable NODE_EXTRA_CA_CERTS file (fail-open)", () => {
    const cas = buildCorporateTrustStore(
      { NODE_EXTRA_CA_CERTS: "/missing.crt" },
      () => {
        throw new Error("ENOENT");
      },
      undefined
    );

    expect(cas).toHaveLength(tls.rootCertificates.length + FISERV_CORPORATE_ROOT_CAS.length);
  });

  it("adds the operating system store when the Node runtime exposes it", () => {
    const getCACertificates = vi.fn().mockReturnValue(["SYSTEM-1", "SYSTEM-2"]);
    const cas = buildCorporateTrustStore({}, () => "", getCACertificates);

    expect(getCACertificates).toHaveBeenCalledWith("system");
    expect(cas.slice(-2)).toEqual(["SYSTEM-1", "SYSTEM-2"]);
  });

  it("reads NODE_EXTRA_CA_CERTS from disk with the default reader", () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "corp-ca-"));
    const caFile = path.join(dir, "extra.pem");
    writeFileSync(caFile, "DISK-PEM", "utf8");

    try {
      expect(buildCorporateTrustStore({ NODE_EXTRA_CA_CERTS: caFile })).toContain("DISK-PEM");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

  it("ignores a failing operating system store (fail-open)", () => {
    const cas = buildCorporateTrustStore({}, () => "", () => {
      throw new Error("unsupported");
    });

    expect(cas).toHaveLength(tls.rootCertificates.length + FISERV_CORPORATE_ROOT_CAS.length);
  });
});

describe("createCorporateTransport", () => {
  let server: Server | undefined;

  afterEach(async () => {
    vi.restoreAllMocks();
    await new Promise<void>((resolve) => (server ? server.close(() => resolve()) : resolve()));
    server = undefined;
  });

  async function startServer(handler: Parameters<typeof createServer>[1]): Promise<string> {
    server = createServer(handler);
    await new Promise<void>((resolve) => server!.listen(0, "127.0.0.1", resolve));
    return `http://127.0.0.1:${(server!.address() as AddressInfo).port}`;
  }

  const postInit = (body = '{"a":1}') => ({
    method: "POST" as const,
    headers: { "Content-Type": "application/json" },
    body,
    signal: AbortSignal.timeout(5_000)
  });

  it("posts the body over http and exposes a fetch-like response", async () => {
    let received = "";
    const baseUrl = await startServer((req, res) => {
      req.on("data", (chunk: Buffer) => (received += chunk.toString("utf8")));
      req.on("end", () => {
        res.writeHead(503, { "Content-Type": "application/json", "Retry-After": "2" });
        res.end('{"error":"down"}');
      });
    });

    const response = await createCorporateTransport([])(`${baseUrl}/api/x`, postInit());

    expect(received).toBe('{"a":1}');
    expect(response.ok).toBe(false);
    expect(response.status).toBe(503);
    expect(response.headers.get("Retry-After")).toBe("2");
    expect(response.headers.get("X-Missing")).toBeNull();
    await expect(response.json()).resolves.toEqual({ error: "down" });
  });

  it("defaults to GET and flags 2xx as ok, joining multi-value headers", async () => {
    let method = "";
    const baseUrl = await startServer((req, res) => {
      method = req.method ?? "";
      res.setHeader("Set-Cookie", ["a=1", "b=2"]);
      res.writeHead(200);
      res.end("{}");
    });

    const response = await createCorporateTransport([])(baseUrl);

    expect(method).toBe("GET");
    expect(response.ok).toBe(true);
    expect(response.headers.get("set-cookie")).toBe("a=1, b=2");
  });

  it("rejects on a connection error", async () => {
    const baseUrl = await startServer((_req, res) => res.end());
    await new Promise<void>((resolve) => server!.close(() => resolve()));
    server = undefined;

    await expect(createCorporateTransport([])(baseUrl, postInit())).rejects.toMatchObject({ code: "ECONNREFUSED" });
  });

  it("passes the extended trust store only to https requests", async () => {
    const requestSpy = vi.spyOn(https, "request").mockImplementation(((_url: URL, options: https.RequestOptions) => {
      const request = new EventEmitter() as EventEmitter & { end: (body?: string) => void };
      request.end = () => {
        const response = Object.assign(new PassThrough(), { statusCode: 200, headers: {} });
        request.emit("response", response);
        response.end(JSON.stringify({ ca: options.ca }));
      };
      return request;
    }) as unknown as typeof https.request);

    const response = await createCorporateTransport(["CORP-CA"])("https://corp.example.com/x", postInit());

    expect(requestSpy).toHaveBeenCalledTimes(1);
    await expect(response.json()).resolves.toEqual({ ca: ["CORP-CA"] });
  });
});

describe("getTransportErrorCode / isTlsTrustError", () => {
  it("reads a code set directly on the error", () => {
    const error = Object.assign(new Error("boom"), { code: "ECONNREFUSED" });
    expect(getTransportErrorCode(error)).toBe("ECONNREFUSED");
    expect(isTlsTrustError(error)).toBe(false);
  });

  it("reads a code nested in error.cause (fetch/undici)", () => {
    const error = new TypeError("fetch failed", {
      cause: Object.assign(new Error("x"), { code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY" })
    });
    expect(getTransportErrorCode(error)).toBe("UNABLE_TO_GET_ISSUER_CERT_LOCALLY");
    expect(isTlsTrustError(error)).toBe(true);
  });

  it("returns undefined/false for non-Error or codeless values", () => {
    expect(getTransportErrorCode("socket closed")).toBeUndefined();
    expect(isTlsTrustError(new Error("no code"))).toBe(false);
  });
});
