/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{js,ts,jsx,tsx}"],
  theme: { extend: {
    colors: { ink: "#17243a", muted: "#718096", brand: "#315efb", canvas: "#f6f8fc" },
    boxShadow: { soft: "0 8px 30px rgba(20, 39, 75, .06)" }
  }},
  plugins: []
};