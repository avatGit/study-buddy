export interface PushMessagePayload {
  notification: {
    title: string;
    body: string;
  };
  data: {
    notificationId: string;
    resourceType: string;
    resourceId: string;
  };
}

export interface PushMessageSender {
  send(fid: string, payload: PushMessagePayload): Promise<void>;
}
