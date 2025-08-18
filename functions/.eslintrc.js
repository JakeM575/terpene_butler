module.exports = {
  env: { node: true, es2021: true },
  overrides: [
    {
      files: ["**/*.ts"],
      parser: "@typescript-eslint/parser",
      plugins: ["@typescript-eslint"],
      extends: [
        "eslint:recommended",
        "plugin:@typescript-eslint/recommended",
        "plugin:prettier/recommended",
      ],
      parserOptions: { ecmaVersion: "latest", sourceType: "module" },
      rules: {
        "max-len": [
          "error",
          {
            code: 120,
            ignoreUrls: true,
            ignoreComments: true,
            ignoreStrings: true,
            ignoreTemplateLiterals: true,
          },
        ],
      },
    },
    {
      files: ["**/*.js"],
      extends: ["eslint:recommended", "plugin:prettier/recommended"],
      parserOptions: { ecmaVersion: "latest", sourceType: "module" },
      rules: {
        "max-len": [
          "error",
          {
            code: 120,
            ignoreUrls: true,
            ignoreComments: true,
            ignoreStrings: true,
            ignoreTemplateLiterals: true,
          },
        ],
      },
    },
  ],
};
