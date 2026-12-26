import { Component } from 'react';
import type { ErrorInfo, ReactNode } from 'react';

import styles from './ErrorBoundary.module.css';
import { StateView } from './StateView';

export interface ErrorBoundaryProps {
  children: ReactNode;
}

interface ErrorBoundaryState {
  hasError: boolean;
}

/**
 * Top-level React error boundary preventing unexpected render exceptions in
 * child routes or third-party widgets from blanking the entire application.
 */
export class ErrorBoundary extends Component<ErrorBoundaryProps, ErrorBoundaryState> {
  state: ErrorBoundaryState = { hasError: false };

  static getDerivedStateFromError(): ErrorBoundaryState {
    return { hasError: true };
  }

  componentDidCatch(_error: Error, _info: ErrorInfo): void {
    // Error details remain visible in the browser console; render fallback UI.
  }

  private readonly handleReset = () => {
    this.setState({ hasError: false });
  };

  render() {
    if (this.state.hasError) {
      return (
        <div className={styles.container}>
          <StateView
            variant="error"
            title="页面渲染异常"
            description="发生了未预期的错误，请尝试重新加载当前视图。"
            actionLabel="重试"
            onAction={this.handleReset}
          />
        </div>
      );
    }

    return this.props.children;
  }
}
