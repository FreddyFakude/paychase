
type PasswordCheck = {
    label: string;
    passed: boolean;
  };
  
  export function evaluatePassword(password: string) {
    const checks: PasswordCheck[] = [
      {
        label: "At least 8 characters",
        passed: password.length >= 8,
      },
      {
        label: "Uppercase and lowercase letters",
        passed: /[A-Z]/.test(password) && /[a-z]/.test(password),
      },
      {
        label: "At least one number",
        passed: /\d/.test(password),
      },
      {
        label: "At least one special character",
        passed: /[^A-Za-z0-9]/.test(password),
      },
    ];
  
    const passedCount = checks.filter((check) => check.passed).length;
  
    return {
      checks,
      passedCount,
      acceptable: password.length >= 8 && passedCount >= 3,
    };
  }
  
  export function PasswordStrength({
    password,
  }: {
    password: string;
  }) {
    if (!password) return null;
  
    const result = evaluatePassword(password);
  
    return (
      <div className="mt-3 space-y-2">
        <div className="flex gap-1.5">
          {[1, 2, 3, 4].map((level) => (
            <div
              key={level}
              className={`h-1.5 flex-1 rounded-full ${
                level <= result.passedCount
                  ? result.acceptable
                    ? "bg-[#16A36A]"
                    : "bg-[#E3A33B]"
                  : "bg-slate-200"
              }`}
            />
          ))}
        </div>
  
        <div className="grid grid-cols-2 gap-x-3 gap-y-1">
          {result.checks.map((check) => (
            <p
              key={check.label}
              className={`text-xs ${
                check.passed ? "text-[#16A36A]" : "text-slate-400"
              }`}
            >
              {check.passed ? "✓" : "○"} {check.label}
            </p>
          ))}
        </div>
  
        <p
          className={`text-xs font-medium ${
            result.acceptable ? "text-[#16A36A]" : "text-slate-500"
          }`}
        >
          {result.acceptable
            ? "Password meets the requirements."
            : "Your password needs improvement."}
        </p>
      </div>
    );
  }
  