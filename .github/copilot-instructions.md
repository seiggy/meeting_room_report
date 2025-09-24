# Custom Instructions and Tweaks go here.

## Meeting Room Analytics Tool Documentation

### Product Context
- **Mission & Vision:** [mission](../.docs/product/mission.md)
- **Technical Architecture:** [tech-stack](../.docs/product/tech-stack.md)
- **Development Roadmap:** [roadmap](../.docs/product/roadmap.md)
- **Decision History:** [decisions](../.docs/product/decisions.md)

### Development Standards
- **Code Style:** [code-style](../.docs/standards/code-style.md)
- **Best Practices:** [best-practices](../.docs/standards/best-practices.md)

### Project Management
- **Active Specs:** [specs](../.docs/specs/)
- **Spec Planning:** Use [create-spec.md](./instructions/create-spec.instructions.md)
- **Tasks Execution:** Use [execute-tasks.md](./instructions/execute-tasks.instructions.md)

## Workflow Instructions

When asked to work on this codebase:

1. **First**, check [roadmap](../.docs/product/roadmap.md) for current priorities
2. **Then**, follow the appropriate instruction file:
   - For new features: [create-spec.md](./instructions/create-spec.instructions.md)
   - For tasks execution: [execute-tasks.md](./instructions/execute-tasks.instructions.md)
3. **Always**, adhere to the standards in the files listed above

## Important Notes

- Product-specific files in `.docs/product/` override any global standards
- User's specific instructions override (or amend) instructions found in `.docs/specs/...`
- Always adhere to established patterns, code style, and best practices documented above.
- If coding standards do not exist in the `.docs/standards` directory, create the folder and copy the templates from the [templates](../templates/) folder.
