"use client";

import { Suspense, useEffect, useRef, useState } from "react";
import { useSearchParams } from "next/navigation";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { z } from "zod";
import Link from "next/link";
import { authService } from "@/services/authService";
import Input from "@/components/Input";
import Button from "@/components/Button";
import LoadingSpinner from "@/components/LoadingSpinner";

const INVALID_LINK = "This confirmation link is invalid or has expired";

const resendSchema = z.object({
  email: z.string().email("Invalid email address"),
});

type ResendForm = z.infer<typeof resendSchema>;

export default function VerifyEmailPage() {
  return (
    <Suspense>
      <VerifyEmail />
    </Suspense>
  );
}

function Shell({ children }: { children: React.ReactNode }) {
  return (
    <div className="min-h-screen flex items-center justify-center bg-gradient-to-br from-primary-50 to-primary-100">
      <div className="w-full max-w-md">
        <div className="bg-white rounded-2xl shadow-xl p-8">
          <div className="text-center mb-8">
            <h1 className="text-3xl font-bold text-gray-900 mb-2">HHQ</h1>
            <p className="text-gray-600">Confirm your email</p>
          </div>
          {children}
        </div>
      </div>
    </div>
  );
}

function ResendLink() {
  const [loading, setLoading] = useState(false);
  const [sent, setSent] = useState(false);
  const {
    register,
    handleSubmit,
    formState: { errors },
  } = useForm<ResendForm>({ resolver: zodResolver(resendSchema) });

  const onSubmit = async (data: ResendForm) => {
    setLoading(true);
    try {
      await authService.resendVerification(data.email);
    } catch {
      // Same confirmation on any outcome so the page never reveals whether an account exists
    } finally {
      setLoading(false);
      setSent(true);
    }
  };

  if (sent) {
    return (
      <p className="text-sm text-gray-700">
        If an account needs confirmation, a new link has been sent. The link expires in 24 hours.
      </p>
    );
  }

  return (
    <form onSubmit={handleSubmit(onSubmit)} className="space-y-4 text-left">
      <Input
        label="Email"
        type="email"
        autoComplete="email"
        placeholder="admin@example.com"
        error={errors.email?.message}
        {...register("email")}
      />
      <Button type="submit" variant="secondary" className="w-full" loading={loading}>
        Resend confirmation email
      </Button>
    </form>
  );
}

function VerifyEmail() {
  const searchParams = useSearchParams();
  const token = (searchParams.get("token") || "").trim();
  const [status, setStatus] = useState<"loading" | "success" | "error">(token ? "loading" : "error");
  const [errorMessage, setErrorMessage] = useState<string>(INVALID_LINK);
  // Guards against the double effect run in React strict mode (the token can only be used once)
  const started = useRef(false);

  useEffect(() => {
    if (!token || started.current) return;
    started.current = true;
    authService
      .verifyEmail(token)
      .then(() => setStatus("success"))
      .catch((err: any) => {
        const message: string =
          err?.response?.data?.message || err?.response?.data?.error || INVALID_LINK;
        setErrorMessage(message);
        setStatus("error");
      });
  }, [token]);

  if (status === "loading") {
    return (
      <Shell>
        <div className="flex flex-col items-center gap-3 py-4">
          <LoadingSpinner />
          <p className="text-gray-600">Confirming your email...</p>
        </div>
      </Shell>
    );
  }

  if (status === "success") {
    return (
      <Shell>
        <div className="text-center">
          <div className="mx-auto w-16 h-16 bg-green-100 rounded-full flex items-center justify-center mb-4">
            <svg className="w-8 h-8 text-green-600" fill="none" viewBox="0 0 24 24" strokeWidth={1.5} stroke="currentColor">
              <path strokeLinecap="round" strokeLinejoin="round" d="m4.5 12.75 6 6 9-13.5" />
            </svg>
          </div>
          <h2 className="text-xl font-bold text-gray-900 mb-2">Email confirmed</h2>
          <p className="text-gray-600 mb-6">Your email is confirmed. You can now sign in.</p>
          <Link
            href="/login"
            className="inline-block px-6 py-2 bg-primary-600 text-white rounded-lg hover:bg-primary-700 transition-colors font-medium"
          >
            Sign in
          </Link>
        </div>
      </Shell>
    );
  }

  return (
    <Shell>
      <div className="space-y-6">
        <div className="flex items-start gap-3 p-4 bg-red-50 border border-red-200 rounded-lg">
          <svg className="w-5 h-5 text-red-500 mt-0.5 flex-shrink-0" fill="none" viewBox="0 0 24 24" strokeWidth={1.5} stroke="currentColor">
            <path strokeLinecap="round" strokeLinejoin="round" d="M12 9v3.75m9-.75a9 9 0 1 1-18 0 9 9 0 0 1 18 0Zm-9 3.75h.008v.008H12v-.008Z" />
          </svg>
          <p className="text-sm text-red-700">
            {errorMessage}. If you already confirmed your email, just sign in. Otherwise request a new link below.
          </p>
        </div>
        <ResendLink />
        <p className="text-center text-sm text-gray-600">
          <Link href="/login" className="text-primary-600 hover:underline font-medium">
            Back to sign in
          </Link>
        </p>
      </div>
    </Shell>
  );
}
